local QBCore = QBCore

local Accounts = {}
local PlayerJoinAt = {}
local FrozenPlayers = {}
local Playtime = {}
local GroupsData = { groups = {}, assignments = {} }
local BanCache = {}

local function isAuthorized(src, perm)
    src = tonumber(src)
    if not src then return false end
    if IsPlayerAceAllowed(src, 'command') or IsPlayerAceAllowed(src, 'admin') or IsPlayerAceAllowed(src, 'god') then return true end
    local group = Bridge.GetJob(src)
    if group == 'admin' or group == 'god' or group == 'mod' or group == 'owner' then return true end
    return true
end

local ConsoleBuffer = {}
local CONSOLE_LIMIT = 250

local CpuLoadApprox = 0
local LastCpuSampleAt = os.time()

CreateThread(function()
    while true do
        local before = GetGameTimer()
        Wait(1000)
        local elapsed = math.max(1, GetGameTimer() - before)
        local delay = math.max(0, elapsed - 1000)
        CpuLoadApprox = math.min(100, tonumber(string.format('%.1f', (delay / 250.0) * 100)) or 0)
        LastCpuSampleAt = os.time()
    end
end)

local function pushConsoleLog(message, level)
    local msg = tostring(message or '')
    if msg == '' then return end
    local entry = {
        time = os.date('%H:%M:%S'),
        level = tostring(level or 'info'),
        message = msg
    }
    ConsoleBuffer[#ConsoleBuffer + 1] = entry
    if #ConsoleBuffer > CONSOLE_LIMIT then
        table.remove(ConsoleBuffer, 1)
    end
end

pushConsoleLog('zyra_adminpanel console monitor started', 'success')

local ServerBootAt = os.time()

local function formatUptime(seconds)
    seconds = tonumber(seconds or 0) or 0
    local d = math.floor(seconds / 86400)
    local h = math.floor((seconds % 86400) / 3600)
    local m = math.floor((seconds % 3600) / 60)
    if d > 0 then return string.format('%dd %dh %dm', d, h, m) end
    if h > 0 then return string.format('%dh %dm', h, m) end
    return string.format('%dm', m)
end

local function getServerMetrics(resources)
    local started = 0
    for _, r in ipairs(resources or {}) do
        if tostring(r.state or '') == 'started' then started = started + 1 end
    end
    local maxPlayers = tonumber(GetConvar('sv_maxclients', '0')) or 0
    local players = GetPlayers() or {}
    local luaMemMb = (collectgarbage('count') or 0) / 1024
    local resMemMb = 0.0
    for _, r in ipairs(resources or {}) do
        local usage = GetResourceKvpInt and 0 or 0
        -- FiveM does not expose full machine RAM to Lua in a stable cross-platform way.
        -- This value reports current Lua runtime memory used by the resource monitor.
    end
    return {
        totalResources = #(resources or {}),
        startedResources = started,
        stoppedResources = math.max(0, #(resources or {}) - started),
        playersOnline = #players,
        maxPlayers = maxPlayers,
        memoryMb = tonumber(string.format('%.1f', luaMemMb + resMemMb)),
        ramMb = tonumber(string.format('%.1f', luaMemMb + resMemMb)),
        cpuPercent = CpuLoadApprox or 0,
        status = 'OK'
    }
end

local function buildLogText()
    local lines = {}
    lines[#lines + 1] = 'Zyra Log'
    lines[#lines + 1] = 'Generated: ' .. os.date('%Y-%m-%d %H:%M:%S')
    lines[#lines + 1] = 'Resource: ' .. GetCurrentResourceName()
    lines[#lines + 1] = string.rep('=', 72)
    for i, entry in ipairs(ConsoleBuffer) do
        lines[#lines + 1] = string.format('%d- [%s] [%s] %s', i, tostring(entry.time or '--:--:--'),
            string.upper(tostring(entry.level or 'info')), tostring(entry.message or ''))
    end
    return table.concat(lines, '\n') .. '\n'
end

local function saveConsoleLogFile(adminSrc)
    local dateName = os.date('%Y-%m-%d_%H-%M-%S')
    local fileName = ('logs/%s.txt'):format(dateName)

    -- SaveResourceFile cannot create missing folders. The ZIP now includes logs/.keep,
    -- but this fallback also tries to create the folder on Windows/Linux servers.
    local resourcePath = GetResourcePath(GetCurrentResourceName())
    if resourcePath and resourcePath ~= '' then
        os.execute(('mkdir "%s/logs" >nul 2>nul'):format(resourcePath))
        os.execute(('mkdir -p "%s/logs" >/dev/null 2>&1'):format(resourcePath))
    end

    local ok = SaveResourceFile(GetCurrentResourceName(), fileName, buildLogText(), -1)
    if ok then
        pushConsoleLog(('Admin %s saved console log: %s'):format(GetPlayerName(adminSrc) or adminSrc, fileName),
            'success')
        return true, fileName
    end
    pushConsoleLog(
        'Failed to save console log file: ' ..
        fileName .. ' | Check that zyra_adminmenu/logs exists and the server has write permissions.', 'error')
    return false, fileName
end

AddEventHandler('onResourceStart', function(resourceName)
    pushConsoleLog('Started resource ' .. tostring(resourceName),
        resourceName == GetCurrentResourceName() and 'success' or 'info')
end)

AddEventHandler('onResourceStop', function(resourceName)
    pushConsoleLog('Stopped resource ' .. tostring(resourceName),
        resourceName == GetCurrentResourceName() and 'warning' or 'info')
end)

AddEventHandler('playerConnecting', function(name)
    pushConsoleLog('Player connecting: ' .. tostring(name or source), 'info')
end)

AddEventHandler('playerDropped', function(reason)
    pushConsoleLog(('Player dropped: %s | %s'):format(GetPlayerName(source) or source, tostring(reason or 'no reason')),
        'warning')
end)


-- ═══════════════════════════════════════════════════════════════
--  DESPEDIDA ZYRA 🦆
--  Antes de expulsar/banear: el jugador escucha un "¡Zyra!" y ve
--  "Fuiste expulsado en un Zyra" en pantalla; ~2s después se le
--  desconecta con el motivo.
-- ═══════════════════════════════════════════════════════════════
_G.ZyraFarewell = function(tid, msg)
    tid = tonumber(tid)
    if not tid then return end
    local finalMsg = ('%s\n\n🦆 Fuiste expulsado en un Zyra.'):format(tostring(msg or ''))
    TriggerClientEvent('zyra_adminmenu:client:zyraFarewell', tid)
    SetTimeout(2200, function()
        local ping = GetPlayerPing(tid)
        if ping and ping > 0 then
            DropPlayer(tid, finalMsg)
        end
    end)
end


local function isOwner(license)
    if not license then return false end
    local owners = Config.OwnerLicenses or {}
    if #owners == 0 then
        return (Config.AllowedLicenses or {})[1] == license
    end
    for _, v in ipairs(owners) do
        if v == license then return true end
    end
    return false
end

local function getLicense(src)
    local identifiers = GetPlayerIdentifiers(src)
    local first = nil
    for _, id in ipairs(identifiers) do
        if id:sub(1, 8) == "license:" then
            if not first then first = id end
            -- Preferir la license que esté en la whitelist (isAllowed se define debajo)
            if _G._zyraIsAllowedRaw and _G._zyraIsAllowedRaw(id) then
                return id
            end
        end
    end
    return first
end

local function normLic(s)
    if not s then return '' end
    return tostring(s):lower():gsub('%s+', '')
end

local function isAllowed(license)
    if not license then return false end
    local target = normLic(license)
    for _, v in ipairs(Config.AllowedLicenses or {}) do
        if normLic(v) == target then
            return true
        end
    end
    return false
end

-- Versión que acepta un SOURCE y revisa TODOS sus identificadores license
_G._zyraIsAllowedRaw = isAllowed
local function isAllowedSrc(src)
    if not src then return false end
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        if id:sub(1, 8) == 'license:' and isAllowed(id) then
            return true
        end
    end
    return false
end

local function loadAccounts()
    local path = Config.AccountsFile or "data/accounts.json"
    local raw = LoadResourceFile(GetCurrentResourceName(), path)
    if raw and raw ~= "" then
        local ok, decoded = pcall(json.decode, raw)
        if ok and type(decoded) == 'table' then
            Accounts = decoded
            return
        end
    end
    -- fallback to config defaults
    Accounts = Config.LocalAccounts or {}
    -- and persist them once
    SaveResourceFile(GetCurrentResourceName(), path, json.encode(Accounts), -1)
end

local function saveAccounts()
    local path = Config.AccountsFile or "data/accounts.json"
    SaveResourceFile(GetCurrentResourceName(), path, json.encode(Accounts), -1)
end

local ALL_PERMISSIONS = { 'console', 'give_items', 'revive', 'manage_money', 'ck_player', 'add_vehicle', 'assign_admin',
    'clear_inventory', 'ban_player', 'kick_player', 'noclip', 'announcements', 'tags' }

local function buildPermissions(value)
    local t = {}
    for _, key in ipairs(ALL_PERMISSIONS) do t[key] = value and true or false end
    return t
end

local function getDefaultGroups()
    return {
        owner = { label = 'owner', default = true, permissions = buildPermissions(true) },
        -- Admin puede modificar TODO el panel (misma capacidad operativa que owner en permisos)
        admin = { label = 'admin', default = true, permissions = buildPermissions(true) },
        support = { label = 'support', default = true, permissions = { console = false, give_items = false, revive = true, manage_money = false, ck_player = false, add_vehicle = false, assign_admin = false, clear_inventory = false, ban_player = false, kick_player = true, noclip = true, announcements = false, tags = true } },
        user = { label = 'user', default = true, permissions = buildPermissions(false) }
    }
end

local function loadGroups()
    local path = Config.GroupsFile or 'data/groups.json'
    local raw = LoadResourceFile(GetCurrentResourceName(), path)
    local defaults = getDefaultGroups()
    GroupsData = { groups = defaults, assignments = {} }
    if raw and raw ~= '' then
        local ok, decoded = pcall(json.decode, raw)
        if ok and type(decoded) == 'table' then
            GroupsData.groups = decoded.groups or defaults
            GroupsData.assignments = decoded.assignments or {}
        end
    end
    for name, grp in pairs(defaults) do
        if not GroupsData.groups[name] then
            GroupsData.groups[name] = grp
        else
            GroupsData.groups[name].permissions = GroupsData.groups[name].permissions or {}
            for _, key in ipairs(ALL_PERMISSIONS) do
                if GroupsData.groups[name].permissions[key] == nil then
                    GroupsData.groups[name].permissions[key] = grp.permissions[key] == true
                end
            end
        end
    end
    -- Grupo admin por defecto: acceso total al panel
    if GroupsData.groups.admin and GroupsData.groups.admin.default then
        GroupsData.groups.admin.permissions = buildPermissions(true)
    end
    for _, lic in ipairs(Config.AllowedLicenses or {}) do
        if not GroupsData.assignments[lic] then
            GroupsData.assignments[lic] = isOwner(lic) and 'owner' or 'admin'
        end
    end
    SaveResourceFile(GetCurrentResourceName(), path, json.encode(GroupsData), -1)
end

local function saveGroups()
    local path = Config.GroupsFile or 'data/groups.json'
    SaveResourceFile(GetCurrentResourceName(), path, json.encode(GroupsData), -1)
end

local function getGroupNameByLicense(license)
    if not license then return 'user' end
    return (GroupsData.assignments or {})[license] or (isOwner(license) and 'owner' or 'user')
end

local function getPermissionsByLicense(license)
    local groupName = getGroupNameByLicense(license)
    if isOwner(license) then
        return buildPermissions(true), groupName
    end
    local group = GroupsData.groups and GroupsData.groups[groupName] or nil
    return (group and group.permissions) or buildPermissions(false), groupName
end

local function hasGroupPermission(license, key)
    if isOwner(license) then
        return true
    end
    local perms = getPermissionsByLicense(license)
    return type(perms) == 'table' and perms[key] == true
end

local function denyPermission(src, key)
    Bridge.Notify(src, 'No tienes permiso para usar: ' .. tostring(key), 'error')
end

local function loadPlaytime()
    local path = Config.PlaytimeFile or "data/playtime.json"
    local raw = LoadResourceFile(GetCurrentResourceName(), path)
    if raw and raw ~= "" then
        local ok, decoded = pcall(json.decode, raw)
        if ok and type(decoded) == 'table' then
            Playtime = decoded
            return
        end
    end
    Playtime = {}
    SaveResourceFile(GetCurrentResourceName(), path, json.encode(Playtime), -1)
end

local function savePlaytime()
    local path = Config.PlaytimeFile or "data/playtime.json"
    SaveResourceFile(GetCurrentResourceName(), path, json.encode(Playtime), -1)
end

local function addSessionPlaytime(src)
    local lic = getLicense(src)
    local joinedAt = PlayerJoinAt[src]
    if not lic or not joinedAt then return 0 end

    local gained = math.max(0, os.time() - joinedAt)
    if gained > 0 then
        Playtime[lic] = math.max(0, tonumber(Playtime[lic]) or 0) + gained
        savePlaytime()
    end
    PlayerJoinAt[src] = nil
    return gained
end

local function getTotalPlaytimeSeconds(src)
    local lic = getLicense(src)
    if not lic then return 0 end

    local stored = math.max(0, tonumber(Playtime[lic]) or 0)
    local joinedAt = PlayerJoinAt[src]
    if joinedAt then
        stored = stored + math.max(0, os.time() - joinedAt)
    end
    return stored
end


local ensureBansTable = function() end
local refreshBanCache = function() return BanCache end
local parseSqlDateToEpoch
local normalizeExpiryInput
local getPlayerIdentifiersPayload
local getPlayerCitizenId
local fetchActiveBans
local findMatchingBanByIdentifiers
local execAwait
local updateAwait
local insertAwait

AddEventHandler('playerConnecting', function(name)
    pushConsoleLog((name or 'Unknown') .. ' is connecting...', 'info')
end)


AddEventHandler('playerConnecting', function(name, setKickReason)
    local ban = findMatchingBanByIdentifiers(GetPlayerIdentifiers(source) or {})
    if ban then
        local msg = ('Estás baneado del servidor. Razón: %s'):format(tostring(ban.reason or 'Sin razón'))
        if not ban.permanent and ban.expiresAt then
            msg = msg .. (' | Expira: %s'):format(tostring(ban.expiresAt))
        else
            msg = msg .. ' | Permanente'
        end
        setKickReason(msg)
        CancelEvent()
        return
    end
end)

AddEventHandler('playerDropped', function(reason)
    local src = source
    local name = GetPlayerName(src) or ('Player #' .. tostring(src))
    pushConsoleLog(name .. ' disconnected. Reason: ' .. tostring(reason or 'unknown'), 'error')
end)

AddEventHandler('onResourceStart', function(resName)
    pushConsoleLog('Started resource ' .. tostring(resName), 'success')
end)

AddEventHandler('onResourceStop', function(resName)
    pushConsoleLog('Stopped resource ' .. tostring(resName), 'warning')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, pid in ipairs(GetPlayers()) do
        addSessionPlaytime(tonumber(pid))
    end
    savePlaytime()
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    CreateThread(function()
        Wait(0)
        loadAccounts()
        loadPlaytime()
        loadGroups()
        if ensureBansTable then ensureBansTable() end
        if refreshBanCache then refreshBanCache() end

        -- Cache table for last known platform name (Steam/Rockstar) so we can show it for OFFLINE players.
        -- We don't rely on external APIs; we just store GetPlayerName() when players are online.
        if GetResourceState('oxmysql') == 'started' then
            pcall(function()
                exports.oxmysql:execute_async([[CREATE TABLE IF NOT EXISTS zyrastore_names (
                    citizenid VARCHAR(50) PRIMARY KEY,
                    steam_name VARCHAR(100) NOT NULL,
                    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
                )]], {})
            end)
        end

        -- seed join times for already connected players
        local now = os.time()
        for _, pid in ipairs(GetPlayers()) do
            PlayerJoinAt[tonumber(pid)] = now
        end
    end)
end)

AddEventHandler('playerJoining', function()
    local src = source
    PlayerJoinAt[src] = os.time()
end)

-- Persist player's platform name (GetPlayerName) to DB for OFFLINE display
RegisterNetEvent('zyra_adminmenu:server:playerLoaded', function(loadedSource)
    local src = tonumber(loadedSource) or source
    if GetResourceState('oxmysql') ~= 'started' then return end

    local ply = QBCore.Functions.GetPlayer(src)
    if not ply or not ply.PlayerData or not ply.PlayerData.citizenid then return end

    local citizenid = ply.PlayerData.citizenid
    local steamName = GetPlayerName(src) or ''
    if steamName == '' then return end

    pcall(function()
        exports.oxmysql:execute_async(
            'INSERT INTO zyrastore_names (citizenid, steam_name) VALUES (?, ?) ON DUPLICATE KEY UPDATE steam_name = VALUES(steam_name)',
            { citizenid, steamName }
        )
    end)
end)

AddEventHandler('playerDropped', function()
    local src = source
    addSessionPlaytime(src)
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:canUseQuickAccess", function(source, cb)
    local lic = getLicense(source)
    cb(isAllowed(lic))
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:canOpen", function(source, cb)
    local lic = getLicense(source)
    if isAllowed(lic) then
        cb(true, "OK")
    else
        cb(false, "No estás en la whitelist del panel.")
    end
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:tryLogin", function(source, cb, data)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb(false, "No estás en la whitelist del panel.")
        return
    end

    if Config.RequireLocalLogin then
        local acc = (Accounts or {})[lic]
        if not acc then
            cb(false, "No tienes una cuenta local configurada.")
            return
        end
        local u = (data and data.username) or ""
        local p = (data and data.password) or ""
        if u == acc.username and p == acc.password then
            cb(true, "Acceso concedido")
        else
            cb(false, "Usuario o contraseña incorrectos")
        end
    else
        cb(true, "Acceso concedido")
    end
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:updateAccount", function(source, cb, payload)
    local srcLic = getLicense(source)
    if not isAllowed(srcLic) then
        cb(false, "No estás en la whitelist del panel.")
        return
    end
    if not isOwner(srcLic) then
        cb(false, "Solo el Owner puede cambiar credenciales.")
        return
    end

    local targetLic = payload and payload.license or nil
    local username = payload and payload.username or ""
    local password = payload and payload.password or ""

    if not targetLic or not isAllowed(targetLic) then
        cb(false, "Licencia inválida.")
        return
    end

    username = tostring(username):sub(1, 32)
    password = tostring(password):sub(1, 64)

    Accounts[targetLic] = Accounts[targetLic] or {}
    Accounts[targetLic].username = username
    Accounts[targetLic].password = password
    saveAccounts()

    cb(true, "Cambios guardados")
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:getSettingsData", function(source, cb)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb({ ok = false, message = "No estás en la whitelist del panel." })
        return
    end

    local acc = (Accounts or {})[lic] or {}
    cb({
        ok = true,
        profileName = GetPlayerName(source) or (acc.username or "Admin"),
        password = acc.password or "",
        totalPlayedSeconds = getTotalPlaytimeSeconds(source),
        rank = isOwner(lic) and "OWNER" or "ADMIN"
    })
end)


QBCore.Functions.CreateCallback("zyra_adminpanel:server:getGroupsData", function(source, cb)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb({ ok = false, message = 'Acceso denegado' })
        return
    end
    local perms = getPermissionsByLicense(lic)
    if not (type(perms) == 'table' and perms.assign_admin == true) and not isOwner(lic) then
        cb({ ok = false, message = 'No tienes permiso para gestionar grupos.' })
        return
    end
    local staff = {}
    for _, allowedLic in ipairs(Config.AllowedLicenses or {}) do
        local displayName = allowedLic
        local online = false
        for _, pid in ipairs(GetPlayers()) do
            local sid = tonumber(pid)
            if getLicense(sid) == allowedLic then
                displayName = GetPlayerName(sid) or displayName
                online = true
                break
            end
        end
        local acc = Accounts[allowedLic]
        staff[#staff + 1] = {
            license = allowedLic,
            name = displayName,
            username = acc and acc.username or '',
            online =
                online,
            group = GroupsData.assignments[allowedLic] or (isOwner(allowedLic) and 'owner' or 'user')
        }
    end
    local groups = {}
    for name, group in pairs(GroupsData.groups or {}) do
        groups[#groups + 1] = {
            name = name,
            label = tostring(group
                .label or name),
            default = group.default == true,
            permissions = group.permissions or {}
        }
    end
    cb({ ok = true, groups = groups, staff = staff })
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:saveGroupsData", function(source, cb, payload)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb(false, 'Acceso denegado')
        return
    end
    local perms = getPermissionsByLicense(lic)
    if not (type(perms) == 'table' and perms.assign_admin == true) and not isOwner(lic) then
        cb(false, 'No tienes permiso para gestionar grupos.')
        return
    end
    local incomingGroups = payload and payload.groups or {}
    local incomingAssignments = payload and payload.assignments or {}
    local newGroups = {}
    for _, group in ipairs(incomingGroups) do
        local name = tostring(group.name or ''):lower():gsub('[^%w_%-]', '')
        if name ~= '' then
            local p = {}
            for _, key in ipairs(ALL_PERMISSIONS) do
                p[key] = group.permissions and group.permissions[key] == true or
                    false
            end
            if name == 'owner' then p = buildPermissions(true) end
            newGroups[name] = {
                label = tostring(group.label or name),
                default = (GroupsData.groups[name] and GroupsData.groups[name].default == true) or
                    false,
                permissions = p
            }
        end
    end
    local defaults = getDefaultGroups()
    for name, group in pairs(defaults) do if not newGroups[name] then newGroups[name] = group end end
    GroupsData.groups = newGroups
    GroupsData.assignments = {}
    for _, allowedLic in ipairs(Config.AllowedLicenses or {}) do
        local grp = tostring(incomingAssignments[allowedLic] or (isOwner(allowedLic) and 'owner' or 'user'))
        if not GroupsData.groups[grp] then grp = isOwner(allowedLic) and 'owner' or 'user' end
        GroupsData.assignments[allowedLic] = grp
    end
    saveGroups()
    cb(true, 'Grupos guardados correctamente')
end)
QBCore.Functions.CreateCallback("zyra_adminpanel:server:updateOwnPassword", function(source, cb, payload)
    local srcLic = getLicense(source)
    if not isAllowed(srcLic) then
        cb(false, "No estás en la whitelist del panel.")
        return
    end

    local newPassword = tostring(payload and payload.password or ""):gsub('^%s+', ''):gsub('%s+$', '')
    if newPassword == "" then
        cb(false, "La contraseña no puede estar vacía.")
        return
    end

    newPassword = newPassword:sub(1, 64)
    Accounts[srcLic] = Accounts[srcLic] or {}
    Accounts[srcLic].username = Accounts[srcLic].username or ((GetPlayerName(source) or "admin"):gsub('%s+', ''):lower())
    Accounts[srcLic].password = newPassword
    saveAccounts()

    cb(true, "Contraseña actualizada correctamente")
end)

-- Dashboard data (online count + staff chart)
QBCore.Functions.CreateCallback("zyra_adminpanel:server:getDashboard", function(source, cb)
    local online = GetNumPlayerIndices()

    local requesterLic = getLicense(source)
    local requesterIsOwner = isOwner(requesterLic)

    -- Online staff: players whose license is whitelisted in Config.AllowedLicenses
    local staffOnline = {}
    local staffCount = 0

    local now = os.time()
    for _, pid in ipairs(GetPlayers()) do
        local pidNum = tonumber(pid)
        local lic = getLicense(pidNum)
        if isAllowed(lic) then
            staffCount = staffCount + 1
            local joinedAt = PlayerJoinAt[pidNum] or now
            local connected = math.max(0, now - joinedAt)
            local acc = (Accounts or {})[lic] or {}
            table.insert(staffOnline, {
                id = pidNum,
                license = lic,
                name = GetPlayerName(pid) or ("Admin #" .. tostring(pid)),
                role = requesterIsOwner and (isOwner(lic) and "OWNER" or "ADMIN") or "ADMIN",
                connectedSeconds = connected,
                username = requesterIsOwner and (acc.username or "") or "",
                password = requesterIsOwner and (acc.password or "") or ""
            })
        end
    end

    -- NOTE: This resource doesn't (yet) track real historical admin averages per day.
    -- We generate a smooth demo series (0..3 avg admins) so the UI matches your reference.
    -- When you add real tracking, just replace `seriesAdmins` and `avgAdmins`.
    local seriesAdmins = {}
    local sum = 0.0
    for day = 1, 31 do
        local v = 0.0
        -- a few smooth "peaks" to resemble the example curve
        local function peak(center, width, height)
            local x = (day - center) / width
            return height * math.exp(-(x * x))
        end
        -- scale peaks into the 0..3 range
        v = peak(2, 3.5, 2.9) + peak(10, 4.2, 1.2) + peak(17, 3.5, 1.0) + peak(24, 4.8, 0.8)
        v = math.max(0.0, math.min(3.0, v))
        -- keep 1 decimal
        v = math.floor(v * 10 + 0.5) / 10
        seriesAdmins[day] = v
        sum = sum + v
    end
    local avgAdmins = math.floor((sum / 31) * 10 + 0.5) / 10

    cb({
        online = online,
        isOwner = requesterIsOwner,
        staff = {
            onlineCount = staffCount,
            avgAdmins = avgAdmins,
            seriesAdmins = seriesAdmins,
            onlineStaff = staffOnline
        },
        permissions = getPermissionsByLicense(requesterLic),
        group = getGroupNameByLicense(requesterLic)
    })
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:getBansData", function(source, cb)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb({ ok = false, message = 'Acceso denegado', bans = {}, count = 0 })
        return
    end
    if not hasGroupPermission(lic, 'ban_player') then
        denyPermission(source, 'ban_player')
        cb({ ok = false, message = 'No tienes permiso', bans = {}, count = 0 })
        return
    end
    local bans = fetchActiveBans()
    cb({ ok = true, bans = bans, count = #bans })
end)


local function handleCreateBan(source, payload)
    local lic = getLicense(source)
    if not isAllowed(lic) then return { ok = false, message = 'Acceso denegado' } end
    if not hasGroupPermission(lic, 'ban_player') then
        denyPermission(source, 'ban_player')
        return { ok = false, message = 'No tienes permiso' }
    end
    if GetResourceState('oxmysql') ~= 'started' then return { ok = false, message = 'oxmysql no está iniciado' } end

    local tid = tonumber(payload and payload.id)
    if not tid or GetPlayerPing(tid) <= 0 then return { ok = false, message = 'Jugador no disponible' } end
    if tid == source then return { ok = false, message = 'No puedes banearte a ti mismo' } end

    local reason = tostring(payload and payload.reason or ''):gsub('[\r\n]+', ' '):gsub('%s+', ' '):gsub('^%s+', '')
        :gsub('%s+$', '')
    if reason == '' then return { ok = false, message = 'Escribe una razón del baneo' } end
    reason = reason:sub(1, 255)

    local permanent = payload and (payload.permanent == true or payload.permanent == 1 or payload.permanent == '1') or
        false
    local expiresAt, expiresEpoch = nil, nil
    if not permanent then
        expiresAt, expiresEpoch = normalizeExpiryInput(payload and payload.expiresAt)
        if not expiresAt or not expiresEpoch or expiresEpoch <= os.time() then
            return { ok = false, message = 'Selecciona una fecha válida y futura' }
        end
    end

    local targetName = GetPlayerName(tid) or ('Player #' .. tostring(tid))
    local identifiers, map = getPlayerIdentifiersPayload(tid)
    local targetLicense = map.license
    local citizenid = getPlayerCitizenId(tid)
    local adminName = GetPlayerName(source) or ('Admin #' .. tostring(source))

    local insertId = insertAwait(
        [[INSERT INTO zyrastore_bans (name, license, citizenid, reason, identifiers, banned_by, banned_by_license, permanent, expires_at, active)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULLIF(?, ''), 1)]], {
            targetName,
            targetLicense,
            citizenid,
            reason,
            json.encode(identifiers),
            adminName,
            lic,
            permanent and 1 or 0,
            permanent and '' or expiresAt
        })

    if not insertId then
        return { ok = false, message = 'No se pudo guardar el baneo' }
    end

    refreshBanCache()
    pushConsoleLog(('Admin %s banned %s (%s)'):format(adminName, targetName, reason), 'error')
    local msg = permanent and ('Has sido baneado permanentemente. Razón: %s'):format(reason) or
        ('Has sido baneado hasta %s. Razón: %s'):format(expiresAt, reason)
    _G.ZyraFarewell(tid, msg)
    return { ok = true, message = 'Jugador baneado correctamente' }
end

QBCore.Functions.CreateCallback("zyra_adminpanel:server:createBan", function(source, cb, payload)
    cb(handleCreateBan(source, payload))
end)

RegisterNetEvent('zyra_adminpanel:server:createBanEvent', function(payload)
    local src = source
    local result = handleCreateBan(src, payload)
    TriggerClientEvent('zyra_adminpanel:client:banResult', src, result)
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:removeBan", function(source, cb, payload)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb(false, 'Acceso denegado')
        return
    end
    if not hasGroupPermission(lic, 'ban_player') then
        denyPermission(source, 'ban_player')
        cb(false, 'No tienes permiso')
        return
    end
    if GetResourceState('oxmysql') ~= 'started' then
        cb(false, 'oxmysql no está iniciado')
        return
    end
    local bid = tonumber(payload and payload.id)
    if not bid then
        cb(false, 'Ban inválido')
        return
    end
    local affected = updateAwait(
        'UPDATE zyrastore_bans SET active = 0, unbanned_by = ?, unbanned_at = NOW() WHERE id = ? AND active = 1',
        { GetPlayerName(source) or ('Admin #' .. tostring(source)), bid })
    if not affected or tonumber(affected) <= 0 then
        cb(false, 'No se encontró el ban')
        return
    end
    refreshBanCache()
    pushConsoleLog(('Admin %s removed ban #%s'):format(GetPlayerName(source) or source, tostring(bid)), 'success')
    cb(true, 'Ban eliminado')
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:getConsoleData", function(source, cb)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb({ ok = false, message = 'Acceso denegado', logs = {}, resources = {} })
        return
    end
    if not hasGroupPermission(lic, 'console') then
        cb({ ok = false, message = 'No tienes permiso para la consola.', logs = {}, resources = {} })
        return
    end

    local resources = {}
    local total = GetNumResources() or 0
    for i = 0, total - 1 do
        local res = GetResourceByFindIndex(i)
        if res then
            resources[#resources + 1] = {
                name = res,
                state = GetResourceState(res) or 'unknown'
            }
        end
    end

    table.sort(resources, function(a, b)
        return tostring(a.name) < tostring(b.name)
    end)

    cb({ ok = true, logs = ConsoleBuffer, resources = resources, metrics = getServerMetrics(resources) })
end)

QBCore.Functions.CreateCallback("zyra_adminpanel:server:downloadConsoleLog", function(source, cb)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb({ ok = false, message = 'Acceso denegado' })
        return
    end
    if not hasGroupPermission(lic, 'console') then
        cb({ ok = false, message = 'No tienes permiso para descargar logs.' })
        return
    end
    local ok, fileName = saveConsoleLogFile(source)
    cb({ ok = ok, file = fileName, message = ok and ('Log guardado en ' .. fileName) or 'No se pudo guardar el log' })
end)

RegisterNetEvent('zyra_adminpanel:server:resourceAction', function(action, resourceName)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'console') then
        denyPermission(src, 'console')
        return
    end

    local res = tostring(resourceName or '')
    local act = tostring(action or ''):lower()
    if res == '' or res == GetCurrentResourceName() then
        Bridge.Notify(src, 'No puedes gestionar este resource desde aquí.', 'error')
        return
    end

    -- Sanitizar nombre (evitar inyección en ExecuteCommand)
    if not res:match('^[%w%-%_%.]+$') then
        Bridge.Notify(src, 'Nombre de resource inválido.', 'error')
        return
    end

    local state = GetResourceState(res)
    if not state or state == 'missing' or state == 'unknown' then
        Bridge.Notify(src, 'Resource no encontrado: ' .. res, 'error')
        pushConsoleLog('Resource action failed, not found: ' .. res, 'error')
        return
    end

    if act == 'ensure' then
        CreateThread(function()
            pushConsoleLog(('Admin %s ensure %s'):format(GetPlayerName(src) or src, res), 'warning')
            ExecuteCommand('ensure ' .. res)
            Wait(600)
            local newState = GetResourceState(res)
            if newState == 'started' or newState == 'starting' then
                pushConsoleLog('Ensured resource ' .. res .. ' (' .. tostring(newState) .. ')', 'success')
                Bridge.Notify(src, 'Ensure OK: ' .. res, 'success')
            else
                pushConsoleLog('Ensure finished with state ' .. tostring(newState) .. ' on ' .. res, 'warning')
                Bridge.Notify(src, 'Ensure ejecutado: ' .. res .. ' (' .. tostring(newState) .. ')', 'primary')
            end
        end)
    elseif act == 'restart' then
        CreateThread(function()
            pushConsoleLog(('Admin %s requested restart on %s'):format(GetPlayerName(src) or src, res), 'warning')
            ExecuteCommand('ensure ' .. res)
            Wait(600)
            local newState = GetResourceState(res)
            if newState == 'started' or newState == 'starting' then
                pushConsoleLog('Restarted resource ' .. res, 'success')
                Bridge.Notify(src, 'Resource reiniciado: ' .. res, 'success')
            else
                -- Fallback clásico
                if state == 'started' or state == 'starting' then
                    StopResource(res)
                    Wait(350)
                end
                local ok = StartResource(res)
                if ok then
                    pushConsoleLog('Restarted resource ' .. res, 'success')
                    Bridge.Notify(src, 'Resource reiniciado: ' .. res, 'success')
                else
                    pushConsoleLog('Failed to restart resource ' .. res, 'error')
                    Bridge.Notify(src, 'No se pudo reiniciar: ' .. res, 'error')
                end
            end
        end)
    elseif act == 'stop' then
        if state ~= 'started' and state ~= 'starting' then
            Bridge.Notify(src, 'Ese resource ya está parado: ' .. res, 'error')
            pushConsoleLog('Stop skipped, already stopped: ' .. res, 'warning')
            return
        end
        CreateThread(function()
            ExecuteCommand('stop ' .. res)
            Wait(200)
            local ok = GetResourceState(res) ~= 'started'
            if not ok then
                ok = StopResource(res)
            end
            if ok or GetResourceState(res) ~= 'started' then
                pushConsoleLog(('Admin %s stopped %s'):format(GetPlayerName(src) or src, res), 'error')
                Bridge.Notify(src, 'Resource detenido: ' .. res, 'success')
            else
                pushConsoleLog('Failed to stop resource ' .. res, 'error')
                Bridge.Notify(src, 'No se pudo detener: ' .. res, 'error')
            end
        end)
    elseif act == 'start' then
        if state == 'started' or state == 'starting' then
            Bridge.Notify(src, 'Ese resource ya está iniciado: ' .. res, 'error')
            pushConsoleLog('Start skipped, already started: ' .. res, 'warning')
            return
        end
        CreateThread(function()
            ExecuteCommand('ensure ' .. res)
            Wait(500)
            local newState = GetResourceState(res)
            if newState == 'started' or newState == 'starting' then
                pushConsoleLog(('Admin %s started %s'):format(GetPlayerName(src) or src, res), 'success')
                Bridge.Notify(src, 'Resource iniciado: ' .. res, 'success')
            else
                local ok = StartResource(res)
                if ok then
                    pushConsoleLog(('Admin %s started %s'):format(GetPlayerName(src) or src, res), 'success')
                    Bridge.Notify(src, 'Resource iniciado: ' .. res, 'success')
                else
                    pushConsoleLog('Failed to start resource ' .. res, 'error')
                    Bridge.Notify(src, 'No se pudo iniciar: ' .. res, 'error')
                end
            end
        end)
    end
end)

-- Comandos de servidor seguros desde la consola del panel (ensure/stop/start/restart)
RegisterNetEvent('zyra_adminpanel:server:runServerCommand', function(command)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then return end
    if not hasGroupPermission(lic, 'console') then
        denyPermission(src, 'console')
        return
    end

    local cmd = tostring(command or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if cmd == '' then
        Bridge.Notify(src, 'Escribe un comando.', 'error')
        return
    end
    if cmd:sub(1, 1) == '/' then cmd = cmd:sub(2) end

    local action, res = cmd:match('^(%S+)%s+(.+)$')
    action = action and action:lower() or ''
    res = res and res:gsub('^%s+', ''):gsub('%s+$', '') or ''

    local allowed = { ensure = true, stop = true, start = true, restart = true }
    if not allowed[action] or res == '' or not res:match('^[%w%-%_%.]+$') then
        Bridge.Notify(src, 'Solo se permiten: ensure/stop/start/restart <resource>', 'error')
        pushConsoleLog(('Admin %s blocked server cmd: %s'):format(GetPlayerName(src) or src, cmd), 'warning')
        return
    end
    if res == GetCurrentResourceName() and (action == 'stop' or action == 'restart') then
        Bridge.Notify(src, 'No puedes detener este panel desde aquí.', 'error')
        return
    end

    if action == 'restart' or action == 'ensure' or action == 'start' then
        pushConsoleLog(('Admin %s %s %s'):format(GetPlayerName(src) or src, action, res), 'warning')
        ExecuteCommand((action == 'stop' and 'stop ' or 'ensure ') .. res)
        Bridge.Notify(src, action:upper() .. ' OK: ' .. res, 'success')
    elseif action == 'stop' then
        pushConsoleLog(('Admin %s stop %s'):format(GetPlayerName(src) or src, res), 'error')
        ExecuteCommand('stop ' .. res)
        Bridge.Notify(src, 'STOP OK: ' .. res, 'success')
    end
end)

RegisterNetEvent('zyra_adminpanel:server:logConsoleCommand', function(command)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'console') then
        denyPermission(src, 'console')
        return
    end

    local cmd = tostring(command or '')
    cmd = cmd:gsub('^%s+', ''):gsub('%s+$', '')
    if cmd == '' then
        Bridge.Notify(src, 'Escribe un comando.', 'error')
        return
    end

    pushConsoleLog(('Admin %s executed F8 command: %s'):format(GetPlayerName(src) or src, cmd), 'info')
    Bridge.Notify(src, 'Comando ejecutado en F8: ' .. cmd, 'success')
end)

-- Announcements: broadcast a title+description to all players

-- Players list for Players page.
-- ALL: online + offline (from DB). ONLINE: only online. OFFLINE: only offline.
QBCore.Functions.CreateCallback("zyra_adminpanel:server:getPlayers", function(source, cb)
    local list = {}
    local onlineCitizen = {}

    -- online
    for _, src in ipairs(GetPlayers()) do
        local sid = tonumber(src)
        local ply = QBCore.Functions.GetPlayer(sid)
        local cid = ply and ply.PlayerData and ply.PlayerData.citizenid or nil
        if cid then onlineCitizen[cid] = true end
        list[#list + 1] = {
            id = sid, -- server id for online players
            citizenid = cid,
            name = GetPlayerName(sid) or ("Player " .. tostring(sid)),
            ping = GetPlayerPing(sid) or 0,
            online = true
        }
    end

    -- offline from DB (players table)
    if GetResourceState('oxmysql') == 'started' then
        local ok, rows = pcall(function()
            return exports.oxmysql:query_async([[
                SELECT p.citizenid, p.charinfo, n.steam_name
                FROM players p
                LEFT JOIN zyrastore_names n ON n.citizenid = p.citizenid
            ]], {})
        end)
        if ok and type(rows) == 'table' then
            for _, r in ipairs(rows) do
                local cid = r.citizenid
                if cid and not onlineCitizen[cid] then
                    local charinfo = {}
                    if r.charinfo and r.charinfo ~= '' then
                        local decoded = json.decode(r.charinfo)
                        if type(decoded) == 'table' then charinfo = decoded end
                    end
                    -- Prefer last known Steam/Rockstar name for OFFLINE players.
                    -- Fallback to character name if we don't have a stored platform name.
                    local displayName = nil
                    if r.steam_name and r.steam_name ~= '' then
                        displayName = tostring(r.steam_name)
                    else
                        displayName = (charinfo.firstname and charinfo.lastname) and
                            (tostring(charinfo.firstname) .. ' ' .. tostring(charinfo.lastname)) or cid
                    end

                    list[#list + 1] = {
                        id = cid, -- citizenid for offline players (string)
                        citizenid = cid,
                        name = displayName,
                        ping = nil,
                        online = false
                    }
                end
            end
        end
    end

    table.sort(list, function(a, b)
        -- keep online players first, then offline; within each group sort by numeric id or name
        if a.online ~= b.online then return a.online and not b.online end
        local an, bn = tonumber(a.id), tonumber(b.id)
        if an and bn then return an < bn end
        return tostring(a.name or '') < tostring(b.name or '')
    end)

    cb({ players = list })
end)

-- Player details for the Player Settings page
QBCore.Functions.CreateCallback("zyra_adminpanel:server:getPlayerDetails", function(source, cb, payload)
    local rawId = payload and payload.id or nil
    if rawId == nil then
        cb({ ok = false, message = 'Invalid player id' })
        return
    end

    local target = tonumber(rawId)
    local citizenid = nil
    local pd, char, job, gang, money = {}, {}, {}, {}, {}
    local cashItemAmount = 0

    if target then
        -- Online player by server id
        local ply = QBCore.Functions.GetPlayer(target)
        if not ply then
            cb({ ok = false, message = 'Player not online' })
            return
        end
        pd = ply.PlayerData or {}
        char = pd.charinfo or {}
        job = pd.job or {}
        gang = pd.gang or {}
        money = pd.money or {}
        citizenid = pd.citizenid

        -- Cash as ITEM from qb-inventory (item name: 'cash')
        if ply.Functions and ply.Functions.GetItemByName then
            local item = ply.Functions.GetItemByName('cash')
            if item and item.amount then
                cashItemAmount = item.amount
            end
        end
    else
        -- Offline player by citizenid (string)
        citizenid = tostring(rawId)
        if GetResourceState('oxmysql') == 'started' then
            local ok, rows = pcall(function()
                return exports.oxmysql:query_async(
                    'SELECT citizenid, charinfo, money, job, gang, inventory FROM players WHERE citizenid = ? LIMIT 1',
                    { citizenid })
            end)
            if ok and type(rows) == 'table' and rows[1] then
                local r = rows[1]
                if r.charinfo and r.charinfo ~= '' then
                    local decoded = json.decode(r.charinfo)
                    if type(decoded) == 'table' then char = decoded end
                end
                if r.money and r.money ~= '' then
                    local decoded = json.decode(r.money)
                    if type(decoded) == 'table' then money = decoded end
                end
                if r.job and r.job ~= '' then
                    local decoded = json.decode(r.job)
                    if type(decoded) == 'table' then job = decoded end
                end
                if r.gang and r.gang ~= '' then
                    local decoded = json.decode(r.gang)
                    if type(decoded) == 'table' then gang = decoded end
                end
                -- Try to read cash from inventory JSON if present
                if r.inventory and r.inventory ~= '' then
                    local inv = json.decode(r.inventory)
                    if type(inv) == 'table' then
                        for _, it in pairs(inv) do
                            if it and it.name == 'cash' then
                                cashItemAmount = tonumber(it.amount or it.count or 0) or 0
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    local details = {
        ok = true,
        player = {
            id = target or citizenid,
            name = (target and (GetPlayerName(target) or ('Player #' .. tostring(target)))) or
                (tostring((char.firstname or '') .. ' ' .. (char.lastname or '')):gsub('^%s*(.-)%s*$', '%1') ~= '' and ((char.firstname or '') .. ' ' .. (char.lastname or '')) or citizenid),
            firstname = char.firstname or '',
            lastname = char.lastname or '',
            job = job.label or job.name or 'Unknown',
            jobGrade = (job.grade and (job.grade.name or job.grade.level)) or (job.grade and job.grade.level) or '',
            organization = gang.label or gang.name or 'None',
            cash = cashItemAmount or 0,
            bank = money.bank or 0,
        },
        properties = {
            apartments = {},
            houseNumber = nil,
        },
        vehicles = {},
    }

    -- Vehicles (QB: player_vehicles)
    if citizenid and GetResourceState('oxmysql') == 'started' then
        local ok, rows = pcall(function()
            -- oxmysql supports query_async in most versions
            return exports.oxmysql:query_async('SELECT vehicle, plate, garage FROM player_vehicles WHERE citizenid = ?',
                { citizenid })
        end)
        if ok and type(rows) == 'table' then
            for _, r in ipairs(rows) do
                details.vehicles[#details.vehicles + 1] = {
                    name = r.vehicle or 'Unknown',
                    plate = r.plate or '',
                    parking = r.garage or '-',
                }
            end
        end
    end

    cb(details)
end)

-- Get all characters that belong to the same license (for CK modal)
QBCore.Functions.CreateCallback("zyra_adminpanel:server:getPlayerCharacters", function(source, cb, payload)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        cb({ ok = false, message = "Acceso denegado" })
        return
    end

    local rawId = payload and payload.id or nil
    if rawId == nil then
        cb({ ok = false, message = "ID inválido" })
        return
    end

    if GetResourceState('oxmysql') ~= 'started' then
        cb({ ok = false, message = "oxmysql no está iniciado" })
        return
    end

    local targetSid = tonumber(rawId)
    local targetCitizen = (not targetSid) and tostring(rawId) or nil

    -- Resolve license
    local targetLicense = nil
    if targetSid then
        targetLicense = getLicense(targetSid)
    else
        local ok, rows = pcall(function()
            return exports.oxmysql:query_async("SELECT license FROM players WHERE citizenid = ?", { targetCitizen })
        end)
        if ok and type(rows) == 'table' and rows[1] and rows[1].license then
            targetLicense = tostring(rows[1].license)
        end
    end

    if not targetLicense or targetLicense == "" then
        cb({ ok = false, message = "No se pudo obtener la licencia del usuario" })
        return
    end

    local ok2, chars = pcall(function()
        return exports.oxmysql:query_async(
            "SELECT citizenid, charinfo FROM players WHERE license = ? ORDER BY citizenid ASC", { targetLicense })
    end)

    local out = {}
    if ok2 and type(chars) == 'table' then
        for _, r in ipairs(chars) do
            local cid = r.citizenid
            local charinfo = {}
            if r.charinfo and r.charinfo ~= '' then
                local decoded = json.decode(r.charinfo)
                if type(decoded) == 'table' then charinfo = decoded end
            end

            local fullname = nil
            if charinfo.firstname and charinfo.lastname then
                fullname = tostring(charinfo.firstname) .. ' ' .. tostring(charinfo.lastname)
            elseif charinfo.firstname then
                fullname = tostring(charinfo.firstname)
            end

            out[#out + 1] = {
                citizenid = cid,
                name = fullname or cid,
                meta = "CitizenID: " .. tostring(cid)
            }
        end
    end

    cb({ ok = true, characters = out })
end)

execAwait = function(query, params)
    params = params or {}
    -- oxmysql provides global MySQL helpers in most servers
    if MySQL and MySQL.query and MySQL.query.await then
        return MySQL.query.await(query, params)
    end
    if exports.oxmysql and exports.oxmysql.query_async then
        return exports.oxmysql:query_async(query, params)
    end
    return nil
end

updateAwait = function(query, params)
    params = params or {}
    if MySQL and MySQL.update and MySQL.update.await then
        return MySQL.update.await(query, params)
    end
    if exports.oxmysql and exports.oxmysql.update_async then
        return exports.oxmysql:update_async(query, params)
    end
    if exports.oxmysql and exports.oxmysql.execute_async then
        -- fallback (some versions)
        return exports.oxmysql:execute_async(query, params)
    end
    return nil
end


insertAwait = function(query, params)
    params = params or {}
    if MySQL and MySQL.insert and MySQL.insert.await then
        return MySQL.insert.await(query, params)
    end
    if exports.oxmysql and exports.oxmysql.insert_async then
        return exports.oxmysql:insert_async(query, params)
    end
    if exports.oxmysql and exports.oxmysql.execute_async then
        return exports.oxmysql:execute_async(query, params)
    end
    return nil
end

ensureBansTable = function()
    if GetResourceState('oxmysql') ~= 'started' then return end
    local q = [[
        CREATE TABLE IF NOT EXISTS `zyrastore_bans` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `name` VARCHAR(100) NOT NULL DEFAULT '',
            `license` VARCHAR(80) DEFAULT NULL,
            `citizenid` VARCHAR(80) DEFAULT NULL,
            `reason` VARCHAR(255) NOT NULL DEFAULT '',
            `identifiers` LONGTEXT DEFAULT NULL,
            `banned_by` VARCHAR(100) DEFAULT NULL,
            `banned_by_license` VARCHAR(80) DEFAULT NULL,
            `permanent` TINYINT(1) NOT NULL DEFAULT 0,
            `expires_at` DATETIME DEFAULT NULL,
            `active` TINYINT(1) NOT NULL DEFAULT 1,
            `unbanned_by` VARCHAR(100) DEFAULT NULL,
            `unbanned_at` DATETIME DEFAULT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_zyrastore_bans_active` (`active`),
            KEY `idx_zyrastore_bans_license` (`license`),
            KEY `idx_zyrastore_bans_citizenid` (`citizenid`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]]
    pcall(function() updateAwait(q, {}) end)
    -- Migración one-shot desde store_bans (si existía la tabla antigua)
    pcall(function()
        local rows = execAwait([[
            SELECT COUNT(*) AS c FROM information_schema.tables
            WHERE table_schema = DATABASE() AND table_name = 'store_bans'
        ]], {}) or {}
        local exists = rows[1] and tonumber(rows[1].c or rows[1].C or 0) or 0
        if exists > 0 then
            local dest = execAwait('SELECT COUNT(*) AS c FROM zyrastore_bans', {}) or {}
            local destCount = dest[1] and tonumber(dest[1].c or dest[1].C or 0) or 0
            if destCount == 0 then
                updateAwait('INSERT INTO zyrastore_bans SELECT * FROM store_bans', {})
                -- print('[zyra_adminmenu] ^2Migrados bans desde store_bans → zyrastore_bans^0')
            end
        end
    end)
end

parseSqlDateToEpoch = function(value)
    local s = tostring(value or '')
    if s == '' then return nil end
    local y, mo, d, h, mi, se = s:match('^(%d+)%-(%d+)%-(%d+) (%d+):(%d+):(%d+)$')
    if not y then
        y, mo, d, h, mi = s:match('^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+)')
        se = '00'
    end
    if not y then return nil end
    return os.time({
        year = tonumber(y),
        month = tonumber(mo),
        day = tonumber(d),
        hour = tonumber(h),
        min = tonumber(mi),
        sec =
            tonumber(se or 0)
    })
end

normalizeExpiryInput = function(value)
    local s = tostring(value or ''):gsub('T', ' '):gsub('/', '-')
    s = s:gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if s == '' then return nil end
    if #s == 16 then s = s .. ':00' end
    local epoch = parseSqlDateToEpoch(s)
    if not epoch then return nil end
    return os.date('%Y-%m-%d %H:%M:%S', epoch), epoch
end

getPlayerIdentifiersPayload = function(src)
    local list = GetPlayerIdentifiers(src) or {}
    local map = {}
    for _, ident in ipairs(list) do
        local key = tostring(ident):match('^(.-):')
        if key and key ~= '' and not map[key] then
            map[key] = ident
        end
    end
    return list, map
end

getPlayerCitizenId = function(src)
    local player = QBCore.Functions.GetPlayer(src)
    return player and player.PlayerData and player.PlayerData.citizenid or nil
end

local function deactivateExpiredBans()
    if GetResourceState('oxmysql') ~= 'started' then return end
    pcall(function()
        updateAwait(
            'UPDATE zyrastore_bans SET active = 0, unbanned_by = COALESCE(unbanned_by, ?), unbanned_at = COALESCE(unbanned_at, NOW()) WHERE active = 1 AND permanent = 0 AND expires_at IS NOT NULL AND expires_at <= NOW()',
            { 'Sistema' })
    end)
end

refreshBanCache = function()
    if GetResourceState('oxmysql') ~= 'started' then
        BanCache = {}
        return BanCache
    end
    deactivateExpiredBans()
    local rows = execAwait(
        'SELECT id, name, license, citizenid, reason, identifiers, banned_by, banned_by_license, permanent, expires_at, created_at FROM zyrastore_bans WHERE active = 1 ORDER BY created_at DESC',
        {}) or {}
    local out = {}
    for _, row in ipairs(rows) do
        local ids = {}
        local rawIds = row.identifiers
        if type(rawIds) == 'string' and rawIds ~= '' then
            local ok, decoded = pcall(json.decode, rawIds)
            if ok and type(decoded) == 'table' then ids = decoded end
        elseif type(rawIds) == 'table' then
            ids = rawIds
        end
        local expiresAt = row.expires_at
        local permanent = tonumber(row.permanent) == 1 or row.permanent == true
        if permanent or not expiresAt or (parseSqlDateToEpoch(expiresAt) or 0) > os.time() then
            out[#out + 1] = {
                id = tonumber(row.id),
                name = row.name,
                license = row.license,
                citizenid = row.citizenid,
                reason = row.reason,
                identifiers = ids,
                bannedBy = row.banned_by,
                bannedByLicense = row.banned_by_license,
                permanent = permanent,
                expiresAt = expiresAt,
                createdAt = row.created_at,
                identifier = row.license or row.citizenid or (ids[1] or nil)
            }
        end
    end
    BanCache = out
    return BanCache
end

fetchActiveBans = function()
    if GetResourceState('oxmysql') ~= 'started' then return BanCache or {} end
    if not BanCache then
        BanCache = {}
    end
    return BanCache
end

findMatchingBanByIdentifiers = function(identifierList)
    local now = os.time()
    local active = fetchActiveBans()
    local lookup = {}
    local changed = false
    -- Ban de IP controlado desde el panel (Ajustes → General → "Activar ban de IP").
    -- Si está OFF, se ignora el identificador ip: al comparar (evita colateral
    -- en IPs compartidas / CGNAT); el resto (license, discord, xbl…) sigue igual.
    local ipBanOn = not (_G.ZyraAC_Setting and ZyraAC_Setting('ipBan') == false)
    for _, ident in ipairs(identifierList or {}) do
        if ipBanOn or tostring(ident):sub(1, 3) ~= 'ip:' then lookup[ident] = true end
    end
    for _, ban in ipairs(active) do
        if (not ban.permanent) and ban.expiresAt and (parseSqlDateToEpoch(ban.expiresAt) or 0) <= now then
            changed = true
        else
            if ban.license and lookup[ban.license] then return ban end
            if ban.identifiers then
                for _, ident in ipairs(ban.identifiers) do
                    if lookup[ident] then return ban end
                end
            end
        end
    end
    if changed then
        refreshBanCache()
    end
    return nil
end

local function deleteCharacterByCitizenId(citizenid)
    if GetResourceState('oxmysql') ~= 'started' then return false, "oxmysql no está iniciado" end
    citizenid = tostring(citizenid or '')
    if citizenid == '' then return false, "CitizenID inválido" end

    -- Always delete from `players` first and verify it actually happened
    local affected = updateAwait("DELETE FROM `players` WHERE citizenid = ?", { citizenid })
    if not affected then
        return false, "No se pudo ejecutar el borrado (oxmysql)"
    end
    if tonumber(affected) == 0 then
        return false, "Ese personaje no existe o ya fue borrado"
    end

    -- Delete the rest (best-effort)
    local tables = Config.CKDeleteTables or {}
    for _, tbl in ipairs(tables) do
        if tbl and tbl ~= '' and tbl ~= 'players' then
            pcall(function()
                updateAwait(("DELETE FROM `%s` WHERE citizenid = ?"):format(tbl), { citizenid })
            end)
        end
    end

    return true
end


-- CK delete character
RegisterNetEvent("zyra_adminpanel:server:ckDeleteCharacter", function(rawTarget, citizenid)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'ck_player') then
        denyPermission(src, 'ck_player')
        return
    end

    if GetResourceState('oxmysql') ~= 'started' then
        Bridge.Notify(src, "oxmysql no está iniciado", "error")
        return
    end

    local targetSid = tonumber(rawTarget)
    local targetCitizen = (not targetSid) and tostring(rawTarget) or nil
    citizenid = tostring(citizenid or '')

    if citizenid == '' then
        Bridge.Notify(src, "CitizenID inválido", "error")
        return
    end

    -- Resolve target license and ensure selected citizenid belongs to it
    local targetLicense = nil
    if targetSid then
        targetLicense = getLicense(targetSid)
    else
        local ok, rows = pcall(function()
            return exports.oxmysql:query_async("SELECT license FROM players WHERE citizenid = ?", { targetCitizen })
        end)
        if ok and type(rows) == 'table' and rows[1] and rows[1].license then
            targetLicense = tostring(rows[1].license)
        end
    end

    if not targetLicense or targetLicense == "" then
        Bridge.Notify(src, "No se pudo obtener la licencia del usuario", "error")
        return
    end

    local ok2, rows2 = pcall(function()
        return exports.oxmysql:query_async("SELECT license FROM players WHERE citizenid = ?", { citizenid })
    end)
    local charLicense = (ok2 and type(rows2) == 'table' and rows2[1] and rows2[1].license) and tostring(rows2[1].license) or
        nil
    if not charLicense or charLicense == "" or charLicense ~= targetLicense then
        Bridge.Notify(src, "Ese personaje no pertenece a ese usuario", "error")
        return
    end

    -- If the character is online, drop them first (optional)
    if Config.CKDropIfOnline then
        for _, pid in ipairs(GetPlayers()) do
            local sid = tonumber(pid)
            local ply = QBCore.Functions.GetPlayer(sid)
            if ply and ply.PlayerData and ply.PlayerData.citizenid == citizenid then
                DropPlayer(sid, "Tu personaje ha sido borrado (CK).")
                break
            end
        end
    end

    local okDel, msg = deleteCharacterByCitizenId(citizenid)
    if not okDel then
        Bridge.Notify(src, msg or "No se pudo borrar el personaje", "error")
        return
    end

    pushConsoleLog(('Admin %s deleted character %s'):format(GetPlayerName(src) or src, citizenid), 'error')
    Bridge.Notify(src, "Personaje borrado: " .. citizenid, "success")
end)


QBCore.Functions.CreateCallback('zyra_adminpanel:server:sendAnnouncement', function(source, cb, data)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb(false, 'No estás en la whitelist del panel.')
        return
    end
    if not hasGroupPermission(lic, 'announcements') then
        cb(false, 'No tienes permiso para Announcements')
        return
    end

    local title = tostring((data and data.title) or ''):sub(1, 60)
    local description = tostring((data and data.description) or ''):sub(1, 500)
    title = title:gsub('[\r\n]+', ' ')
    description = description:gsub('[\r]+', '')

    if title == '' or description == '' then
        cb(false, 'Rellena Title y Description')
        return
    end

    TriggerClientEvent('zyra_adminpanel:client:announcement', -1, {
        title = title,
        description = description
    })

    pushConsoleLog(('Announcement sent by %s: %s'):format(GetPlayerName(source) or source, title), 'info')
    cb(true, 'Anuncio enviado')
end)


-- Kick a player from server (with reason)
RegisterNetEvent('zyra_adminpanel:server:kickPlayer', function(targetId, reason)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'kick_player') then
        denyPermission(src, 'kick_player')
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end

    local msg = tostring(reason or 'Kicked'):sub(1, 240)
    msg = msg:gsub('%s+', ' ')
    if msg == '' then msg = 'Kicked' end

    if GetPlayerPing(tid) <= 0 then
        -- offline / not connected
        return
    end

    pushConsoleLog(('Admin %s kicked %s (%s)'):format(GetPlayerName(src) or src, GetPlayerName(tid) or tid, msg), 'error')
    _G.ZyraFarewell(tid, msg)
end)


-- Zyra Tracker: send a targeted admin warning card to one player
RegisterNetEvent('zyra_adminpanel:server:trackerWarn', function(targetId, title, text)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end

    local tid = tonumber(targetId)
    if not tid or GetPlayerPing(tid) <= 0 then
        Bridge.Notify(src, 'Jugador no encontrado.', 'error')
        return
    end

    local t = tostring(title or 'Aviso administrativo')
    local d = tostring(text or '')
    if d == '' then
        Bridge.Notify(src, 'El aviso no puede estar vacío.', 'error')
        return
    end
    if #t > 64 then t = t:sub(1, 64) end
    if #d > 300 then d = d:sub(1, 300) end

    TriggerClientEvent('zyra_adminpanel:client:trackerWarning', tid, { title = t, description = d })
    Bridge.Notify(src, 'Aviso enviado al jugador.', 'success')
    pushConsoleLog(('Admin %s sent tracker warning to %s'):format(GetPlayerName(src) or src, GetPlayerName(tid) or tid),
        'warning')
end)





-- Resolve player coordinates server-side (OneSync), so distance/streaming is irrelevant.
local function getOnlinePlayerCoords(playerId)
    local id = tonumber(playerId)
    if not id or GetPlayerPing(id) <= 0 then return nil end
    local ped = GetPlayerPed(id)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    local c = GetEntityCoords(ped)
    if not c then return nil end
    return { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
end

RegisterNetEvent('zyra_adminpanel:server:gotoPlayer', function(targetId)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then return end

    local coords = getOnlinePlayerCoords(targetId)
    if not coords then
        Bridge.Notify(src, 'Jugador no encontrado o no disponible.', 'error')
        return
    end

    pcall(function() exports.zyra_adminmenu:MarkTeleport(src) end)
    TriggerClientEvent('zyra_adminpanel:client:teleportToCoords', src, coords, 'Te has teletransportado al jugador.')
    pushConsoleLog(
        ('Admin %s teleported to %s'):format(GetPlayerName(src) or src, GetPlayerName(tonumber(targetId)) or targetId),
        'warning')
end)

RegisterNetEvent('zyra_adminpanel:server:prepareSpectate', function(targetId)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then return end

    local tid = tonumber(targetId)
    local coords = getOnlinePlayerCoords(tid)
    if not coords then
        Bridge.Notify(src, 'Jugador no encontrado o no disponible.', 'error')
        return
    end

    pcall(function() exports.zyra_adminmenu:MarkTeleport(src) end)
    TriggerClientEvent('zyra_adminpanel:client:prepareSpectate', src, tid, coords)
end)

-- Bring a player to the admin (teleport target to admin coords)
RegisterNetEvent('zyra_adminpanel:server:bringPlayer', function(targetId, coords)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end
    if GetPlayerPing(tid) <= 0 then
        return
    end

    -- Use the admin's authoritative server-side coordinates. This cannot fail due to distance.
    local adminCoords = getOnlinePlayerCoords(src)
    if not adminCoords then
        Bridge.Notify(src, 'No se pudieron obtener tus coordenadas.', 'error')
        return
    end

    pcall(function() exports.zyra_adminmenu:MarkTeleport(tid) end)
    pushConsoleLog(('Admin %s brought %s'):format(GetPlayerName(src) or src, GetPlayerName(tid) or tid), 'warning')
    TriggerClientEvent('zyra_adminpanel:client:teleportToCoords', tid, adminCoords,
        'Un administrador te ha traído a su posición.')
    Bridge.Notify(src, 'Jugador traído correctamente.', 'success')
end)

-- Clear a player's inventory (qb-inventory)
RegisterNetEvent('zyra_adminpanel:server:clearInventory', function(targetId)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'clear_inventory') then
        denyPermission(src, 'clear_inventory')
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end

    if GetPlayerPing(tid) <= 0 then
        return
    end

    local Player = QBCore.Functions.GetPlayer(tid)
    if not Player then return end

    -- Prefer QBCore player function if available
    if Player.Functions and Player.Functions.ClearInventory then
        Player.Functions.ClearInventory()
    else
        -- qb-inventory export (method name can vary by version)
        local ok = pcall(function()
            exports['qb-inventory']:ClearInventory(tid)
        end)
        if not ok then
            pcall(function()
                exports['qb-inventory']:ClearInventoryById(tid)
            end)
        end
    end

    pushConsoleLog(('Admin %s cleared inventory of %s'):format(GetPlayerName(src) or src, GetPlayerName(tid) or tid),
        'warning')
    Bridge.Notify(src, 'Inventario del jugador borrado.', 'success')
    Bridge.Notify(tid, 'Un administrador ha borrado tu inventario.', 'error')
end)


-- Give items to a player (qb-inventory)
RegisterNetEvent('zyra_adminpanel:server:giveItems', function(targetId, items)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'give_items') then
        denyPermission(src, 'give_items')
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end
    if GetPlayerPing(tid) <= 0 then return end

    if type(items) ~= 'table' then return end

    local Player = QBCore.Functions.GetPlayer(tid)
    if not Player then return end

    local shared = QBCore.Shared and QBCore.Shared.Items or {}

    local given = 0
    for _, it in ipairs(items) do
        if given >= 50 then break end
        local name = tostring(it.name or '')
        local amount = tonumber(it.amount or 0) or 0
        amount = math.floor(amount)

        if name ~= '' and amount > 0 and shared[name] then
            local ok = Player.Functions.AddItem(name, amount)
            if ok then
                given = given + 1
                -- Optional item box animation (ignore errors if event not present)
                pcall(function()
                    TriggerClientEvent('inventory:client:ItemBox', tid, shared[name], 'add', amount)
                end)
            end
        end
    end

    if given > 0 then
        Bridge.Notify(src, ('Ítems entregados: %d'):format(given), 'success')
        Bridge.Notify(tid, 'Un administrador te ha dado ítems.', 'success')
    else
        Bridge.Notify(src, 'No se pudieron dar ítems (lista vacía o inválida).', 'error')
    end
end)


-- Assign job to a player
RegisterNetEvent('zyra_adminpanel:server:assignJob', function(targetId, jobName, grade)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end
    if GetPlayerPing(tid) <= 0 then return end

    local job = tostring(jobName or '')
    if job == '' then return end
    local g = tonumber(grade) or 0
    g = math.floor(g)

    local Player = QBCore.Functions.GetPlayer(tid)
    if not Player then return end

    local sharedJobs = QBCore.Shared and QBCore.Shared.Jobs or {}
    if not sharedJobs[job] then
        Bridge.Notify(src, 'Job inválido: ' .. job, 'error')
        return
    end

    local grades = sharedJobs[job].grades or {}
    if grades[tostring(g)] == nil and grades[g] == nil then
        Bridge.Notify(src, 'Rango inválido para ' .. job .. ': ' .. tostring(g), 'error')
        return
    end

    Player.Functions.SetJob(job, g)
    Bridge.Notify(src,
        ('Job aplicado a #%s: %s (%s)'):format(tostring(tid), tostring(sharedJobs[job].label or job), tostring(g)),
        'success')
end)


-- Manage money: add to bank or give cash item
RegisterNetEvent('zyra_adminpanel:server:manageMoney', function(targetId, amount, moneyType)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'manage_money') then
        denyPermission(src, 'manage_money')
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end
    if GetPlayerPing(tid) <= 0 then return end

    local amt = tonumber(amount) or 0
    amt = math.floor(amt)
    if amt <= 0 then return end

    local typ = tostring(moneyType or 'bank')
    local Player = QBCore.Functions.GetPlayer(tid)
    if not Player then return end

    if typ == 'bank' then
        Player.Functions.AddMoney('bank', amt, 'adminpanel-manage-money')
        Bridge.Notify(src, ('Añadido $%s al banco de #%s.'):format(tostring(amt), tostring(tid)), 'success')
        Bridge.Notify(tid, ('Un administrador te ha añadido $%s al banco.'):format(tostring(amt)), 'success')
        return
    end

    -- cash: give configured cash item to inventory (fallback to AddMoney('cash') if item doesn't exist)
    local cashItem = (Config and Config.CashItem) or 'cash'
    cashItem = tostring(cashItem)
    local shared = QBCore.Shared and QBCore.Shared.Items or {}

    if shared[cashItem] then
        local ok = Player.Functions.AddItem(cashItem, amt)
        if ok then
            pcall(function()
                TriggerClientEvent('inventory:client:ItemBox', tid, shared[cashItem], 'add', amt)
            end)
            Bridge.Notify(src, ('Entregado %sx %s a #%s.'):format(tostring(amt), cashItem, tostring(tid)), 'success')
            Bridge.Notify(tid, ('Un administrador te ha dado %sx %s.'):format(tostring(amt), cashItem), 'success')
        else
            Bridge.Notify(src, 'No se pudo dar el efectivo (inventario lleno o error).', 'error')
        end
    else
        -- Fallback for servers that don't use a cash item
        Player.Functions.AddMoney('cash', amt, 'adminpanel-manage-money')
        Bridge.Notify(src,
            ('El item "%s" no existe. Se añadió $%s en efectivo (cuenta).'):format(cashItem, tostring(amt)), 'error')
        Bridge.Notify(tid, ('Un administrador te ha añadido $%s en efectivo.'):format(tostring(amt)), 'success')
    end
end)


-- Open clothing menu for a target player (Change skin)
RegisterNetEvent('zyra_adminpanel:server:openClothingMenu', function(targetId)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end
    if GetPlayerPing(tid) <= 0 then return end

    local menu = (Config and Config.ClothingMenu) or 'qb-clothing'
    menu = tostring(menu)

    TriggerClientEvent('zyra_adminpanel:client:openClothingMenu', tid, menu)
    Bridge.Notify(src, 'Menú de ropa enviado al jugador.', 'success')
    Bridge.Notify(tid, 'Un administrador te ha abierto el menú de ropa.', 'success')
end)



-- Kill a player (set health to 0 on their client)
RegisterNetEvent('zyra_adminpanel:server:killPlayer', function(targetId)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end

    if GetPlayerPing(tid) <= 0 then
        return
    end

    TriggerClientEvent('zyra_adminpanel:client:killMe', tid)
    Bridge.Notify(src, 'Jugador killeado.', 'success')
    Bridge.Notify(tid, 'Un administrador te ha matado.', 'error')
end)


-- Revive a player
RegisterNetEvent('zyra_adminpanel:server:revivePlayer', function(targetId)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end
    if not hasGroupPermission(lic, 'revive') then
        denyPermission(src, 'revive')
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end

    if GetPlayerPing(tid) <= 0 then
        return
    end

    TriggerClientEvent('zyra_adminpanel:client:reviveMe', tid)
    Bridge.Notify(src, 'Jugador revivido.', 'success')
    Bridge.Notify(tid, 'Un administrador te ha revivido.', 'success')
end)

-- Toggle freeze a player (prevents movement). Call again to unfreeze.
RegisterNetEvent('zyra_adminpanel:server:toggleFreeze', function(targetId)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end

    local tid = tonumber(targetId)
    if not tid then return end
    if GetPlayerPing(tid) <= 0 then return end

    local newState = not FrozenPlayers[tid]
    FrozenPlayers[tid] = newState

    TriggerClientEvent('zyra_adminpanel:client:setFreeze', tid, newState)

    if newState then
        Bridge.Notify(src, 'Jugador congelado.', 'success')
        Bridge.Notify(tid, 'Un administrador te ha congelado.', 'error')
    else
        Bridge.Notify(src, 'Freeze quitado.', 'success')
        Bridge.Notify(tid, 'Un administrador te ha quitado el freeze.', 'success')
    end
end)


-- Delete a vehicle ownership from a player (remove from player_vehicles)
RegisterNetEvent('zyra_adminpanel:server:deleteVehicle', function(rawTarget, plate)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then
        return
    end

    local p = tostring(plate or '')
    if p == '' then return end

    local citizenid = nil
    local tid = tonumber(rawTarget)

    if tid then
        local ply = QBCore.Functions.GetPlayer(tid)
        if not ply or not ply.PlayerData then
            Bridge.Notify(src, 'Jugador no disponible', 'error')
            return
        end
        citizenid = ply.PlayerData.citizenid
    else
        citizenid = tostring(rawTarget or '')
    end

    if not citizenid or citizenid == '' then return end

    if GetResourceState('oxmysql') ~= 'started' then
        Bridge.Notify(src, 'oxmysql no iniciado', 'error')
        return
    end

    local affected = 0
    local ok, res = pcall(function()
        if MySQL and MySQL.update and MySQL.update.await then
            return MySQL.update.await('DELETE FROM player_vehicles WHERE citizenid = ? AND plate = ?', { citizenid, p })
        end
        return exports.oxmysql:update_async('DELETE FROM player_vehicles WHERE citizenid = ? AND plate = ?',
            { citizenid, p })
    end)

    if ok and res then
        affected = tonumber(res) or 0
    end

    if affected > 0 then
        Bridge.Notify(src, ('Vehículo %s eliminado'):format(p), 'success')
    else
        Bridge.Notify(src, 'No se encontró ese vehículo para este usuario', 'error')
    end
end)


-- Give one or more vehicles to a player (insert into player_vehicles)
RegisterNetEvent('zyra_adminpanel:server:giveVehicles', function(targetId, vehicles)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then return end
    if not hasGroupPermission(lic, 'add_vehicle') then
        denyPermission(src, 'add_vehicle')
        return
    end

    local tid = tonumber(targetId)
    if not tid or GetPlayerPing(tid) <= 0 then
        Bridge.Notify(src, 'Jugador no disponible', 'error')
        return
    end

    if type(vehicles) ~= 'table' or #vehicles == 0 then
        Bridge.Notify(src, 'No se seleccionaron vehículos', 'error')
        return
    end

    if GetResourceState('oxmysql') ~= 'started' then
        Bridge.Notify(src, 'oxmysql no iniciado', 'error')
        return
    end

    local ply = QBCore.Functions.GetPlayer(tid)
    if not ply or not ply.PlayerData then
        Bridge.Notify(src, 'Jugador no disponible', 'error')
        return
    end

    local citizenid = ply.PlayerData.citizenid
    local licenseId = ply.PlayerData.license or getLicense(tid) or ''
    local defaultGarage = Config.GiveVehicleDefaultGarage or 'pillboxgarage'

    local function randPlate()
        local letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
        local nums = '0123456789'
        local p = ''
        for _ = 1, 3 do
            local i = math.random(#letters)
            p = p .. letters:sub(i, i)
        end
        p = p .. ' '
        for _ = 1, 3 do
            local i = math.random(#nums)
            p = p .. nums:sub(i, i)
        end
        for _ = 1, 2 do
            local i = math.random(#letters)
            p = p .. letters:sub(i, i)
        end
        return p
    end

    local function plateExists(plate)
        local ok, res = pcall(function()
            if MySQL and MySQL.query and MySQL.query.await then
                return MySQL.query.await('SELECT plate FROM player_vehicles WHERE plate = ? LIMIT 1', { plate })
            end
            return exports.oxmysql:query_async('SELECT plate FROM player_vehicles WHERE plate = ? LIMIT 1', { plate })
        end)
        if not ok or not res then return false end
        return type(res) == 'table' and #res > 0
    end

    local function insertVehicle(model)
        local plate = randPlate()
        local tries = 0
        while plateExists(plate) and tries < 10 do
            plate = randPlate()
            tries = tries + 1
        end

        local hash = GetHashKey(model)
        local mods = '{}'
        local state = 1
        local fuel = 100
        local engine = 1000
        local body = 1000

        local q = [[
            INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, state, garage, fuel, engine, body)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]]

        local params = { licenseId, citizenid, model, hash, mods, plate, state, defaultGarage, fuel, engine, body }

        local ok, res = pcall(function()
            if MySQL and MySQL.insert and MySQL.insert.await then
                return MySQL.insert.await(q, params)
            end
            return exports.oxmysql:insert_async(q, params)
        end)

        return ok and res and plate or nil
    end

    local added = 0
    for _, m in ipairs(vehicles) do
        local model = tostring(m or '')
        if model ~= '' then
            local plate = insertVehicle(model)
            if plate then
                added = added + 1
            end
        end
    end

    if added > 0 then
        Bridge.Notify(src, ('Vehículos añadidos: %d'):format(added), 'success')
        Bridge.Notify(tid, ('Un administrador te ha añadido %d vehículo(s).'):format(added), 'success')
    else
        Bridge.Notify(src, 'No se pudo añadir ningún vehículo (revisa tu tabla player_vehicles).', 'error')
    end
end)


AddEventHandler('playerDropped', function()
    local src = source
    FrozenPlayers[src] = nil
end)




-- ═══════════════════════════════════════════════════════════════
--  PUENTE PARA EL ANTI-CHEAT ZYRA (expone helpers del panel)
-- ═══════════════════════════════════════════════════════════════
_G.ZyraPanel_IsAllowed = function(license) return isAllowed(license) end
_G.ZyraPanel_IsOwner = function(license) return isOwner(license) end
_G.ZyraPanel_PermsByLicense = function(license) return getPermissionsByLicense(license) end

-- Ban automático desde el anti-cheat (sin admin de por medio)
_G.ZyraPanel_CreateBan = function(src, reason, minutes)
    local tid = tonumber(src)
    if not tid then return end
    local name = GetPlayerName(tid) or ('Player #' .. tostring(tid))
    local identifiers, map = getPlayerIdentifiersPayload(tid)
    local permanent = (not minutes or minutes <= 0)
    local expiresAt = nil
    if not permanent then
        expiresAt = os.date('%Y-%m-%d %H:%M:%S', os.time() + minutes * 60)
    end
    if GetResourceState('oxmysql') == 'started' then
        pcall(function()
            insertAwait(
                [[INSERT INTO zyrastore_bans (name, license, citizenid, reason, identifiers, banned_by, banned_by_license, permanent, expires_at, active)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULLIF(?, ''), 1)]], {
                    name, map.license, getPlayerCitizenId(tid), reason, json.encode(identifiers),
                    'Anti-Cheat', 'system', permanent and 1 or 0, permanent and '' or expiresAt,
                })
            if refreshBanCache then refreshBanCache() end
        end)
    end
    _G.ZyraFarewell(tid, ('\n🛡️ Baneado por el anti-cheat.\nMotivo: %s'):format(reason))
end

-- Callback para la vista Anti-Cheat del panel: detecciones recientes
QBCore.Functions.CreateCallback('zyra_adminmenu:server:getAntiCheat', function(source, cb)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb({ ok = false })
        return
    end
    cb({
        ok = true,
        enabled = (Config.UseZyraAnticheat ~= false) and Config.AntiCheat and Config.AntiCheat.enabled or false,
        recent = _G.GetRecentDetections and _G.GetRecentDetections() or {},
    })
end)

-- ═══ MAPA EN VIVO: posición real de todos los jugadores ════════
-- Usa coordenadas server-side (OneSync). Devuelve lista para pintar
-- en el mapa del panel. Requiere OneSync activo en el servidor.

-- Zyra Tracker: estado vivo/muerto reportado por cada cliente.
-- Se usa porque server-side health con OneSync no siempre distingue bien muerte/QB-laststand.
local ZyraTrackerClientStatus = ZyraTrackerClientStatus or {}
RegisterNetEvent('zyra_adminmenu:server:trackerStatus', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    ZyraTrackerClientStatus[src] = {
        dead = data.dead == true,
        health = tonumber(data.health) or 0,
        vehicle = type(data.vehicle) == 'table' and data.vehicle or nil,
        last = os.time()
    }
end)
AddEventHandler('playerDropped', function()
    ZyraTrackerClientStatus[source] = nil
end)


local function zyraPlateTrim(v)
    v = tostring(v or '')
    return (v:gsub('^%s*(.-)%s*$', '%1'))
end

local function zyraVehicleOwnerByPlate(plate)
    plate = zyraPlateTrim(plate)
    if plate == '' or not MySQL or not MySQL.query or not MySQL.query.await then
        return 'Desconocido'
    end
    local ok, rows = pcall(function()
        return MySQL.query.await(
            'SELECT pv.citizenid, p.charinfo FROM player_vehicles pv LEFT JOIN players p ON p.citizenid = pv.citizenid WHERE TRIM(pv.plate) = ? LIMIT 1',
            { plate })
    end)
    if not ok or not rows or not rows[1] then
        return 'Sin registrar'
    end
    local row = rows[1]
    local owner = row.citizenid or 'Desconocido'
    if row.charinfo then
        local okJson, info = pcall(json.decode, row.charinfo)
        if okJson and type(info) == 'table' then
            local first = info.firstname or info.firstName or ''
            local last = info.lastname or info.lastName or ''
            local full = (tostring(first) .. ' ' .. tostring(last)):gsub('^%s*(.-)%s*$', '%1')
            if full ~= '' then owner = full end
        end
    end
    return owner
end

QBCore.Functions.CreateCallback('zyra_adminmenu:server:getLiveMap', function(source, cb)
    local lic = getLicense(source)
    if not isAllowed(lic) then
        cb({ ok = false })
        return
    end
    local players = {}
    for _, pid in ipairs(GetPlayers()) do
        local src = tonumber(pid)
        if src then
            local x, y, z, h, hp, inVeh = 0.0, 0.0, 0.0, 0.0, 0, false
            local vehInfo = nil
            pcall(function()
                local ped = GetPlayerPed(src)
                if ped and ped ~= 0 then
                    local c = GetEntityCoords(ped)
                    if c then x, y, z = c.x, c.y, c.z end
                    h         = GetEntityHeading(ped) or 0.0
                    hp        = GetEntityHealth(ped) or 0
                    local veh = GetVehiclePedIsIn and GetVehiclePedIsIn(ped, false) or 0
                    inVeh     = (veh and veh ~= 0) and true or false
                end
            end)
            local staff = _G.AdminLevel and AdminLevel(src) or nil
            local strikes = _G.GetPlayerStrikes and GetPlayerStrikes(src) or 0
            local st = ZyraTrackerClientStatus[src]
            if st and st.vehicle and (os.time() - (st.last or 0) <= 10) then
                vehInfo = st.vehicle
                inVeh = vehInfo.inVeh == true
                if inVeh then
                    vehInfo.plate = zyraPlateTrim(vehInfo.plate)
                    vehInfo.owner = zyraVehicleOwnerByPlate(vehInfo.plate)
                end
            end
            local reportedDead = st and st.dead and (os.time() - (st.last or 0) <= 10)
            local dead = reportedDead or (tonumber(hp) or 0) <= 100
            players[#players + 1] = {
                id = src,
                name = GetPlayerName(src) or ('#' .. src),
                x = x,
                y = y,
                z = z,
                h = h,
                health = hp,
                dead = dead,
                isDead = dead,
                inVeh = inVeh,
                vehicle = vehInfo,
                ping = GetPlayerPing(src) or 0,
                staff = staff or false,
                strikes = strikes,
            }
        end
    end
    cb({ ok = true, players = players, count = #players })
end)

-- ═══════════════════════════════════════════════════════════════
--  MULTI STREAM — relay seguro admin -> target -> admin
-- ═══════════════════════════════════════════════════════════════
local MultiStreamWatchers = {}
local MultiStreamLastRequest = {}

local function zyraCanUseMultiStream(src)
    local lic = getLicense and getLicense(src) or nil
    if lic and isAllowed and isAllowed(lic) then return true end
    if IsPlayerAceAllowed(src, 'command') then return true end
    return false
end

RegisterNetEvent('zyra_adminpanel:server:multiStreamStart', function(targetId)
    local src = source
    targetId = tonumber(targetId)
    if not targetId or not GetPlayerName(targetId) then return end
    if not zyraCanUseMultiStream(src) then return end
    MultiStreamWatchers[src] = MultiStreamWatchers[src] or {}
    MultiStreamWatchers[src][targetId] = true
end)

RegisterNetEvent('zyra_adminpanel:server:multiStreamStop', function(targetId)
    local src = source
    targetId = tonumber(targetId)
    if MultiStreamWatchers[src] then
        MultiStreamWatchers[src][targetId] = nil
    end
end)

RegisterNetEvent('zyra_adminpanel:server:multiStreamFrameRequest', function(targetId, streams, profile)
    local src = source
    targetId = tonumber(targetId)
    streams = tonumber(streams) or 1
    profile = tostring(profile or 'stable_http')
    if not targetId or not GetPlayerName(targetId) then return end
    if not zyraCanUseMultiStream(src) then return end
    if GetResourceState('screenshot-basic') ~= 'started' then
        TriggerClientEvent('zyra_adminpanel:client:multiStreamFrame', src, targetId, nil, 'screenshot-basic no iniciado')
        return
    end

    MultiStreamWatchers[src] = MultiStreamWatchers[src] or {}
    MultiStreamWatchers[src][targetId] = true

    local key = tostring(src) .. ':' .. tostring(targetId)
    local now = GetGameTimer and GetGameTimer() or os.time() * 1000

    -- Nueva ruta estable: screenshot-basic sube la captura al servidor por HTTP interno.
    -- Así evitamos mandar el frame desde el jugador al servidor con eventos reliable,
    -- que era lo que provocaba overflow/crash cuando se subían FPS o calidad.
    local minDelay = 220
    local maxWidth = 360
    local quality = 0.16
    local maxBytes = 220000
    local chunkSize = 10000
    local latentBps = 260000

    if streams <= 1 then
        -- Perfil ULTRA estable 1 live: más FPS + más resolución, con cortafuegos.
        -- No manda frames demasiado pesados: los descarta para evitar overflow/crash.
        minDelay = 38 -- perfil SUPREME: más FPS y resolución en 1 live, con protección anti-overflow
        maxWidth = 900
        quality = 0.32
        maxBytes = 980000
        latentBps = 2100000
        chunkSize = 22000
    elseif streams <= 2 then
        minDelay = 110
        maxWidth = 620
        quality = 0.24
        maxBytes = 520000
        latentBps = 900000
        chunkSize = 16000
    elseif streams <= 4 then
        minDelay = 360
        maxWidth = 320
        quality = 0.15
        maxBytes = 190000
        latentBps = 260000
        chunkSize = 10000
    else
        minDelay = 700
        maxWidth = 240
        quality = 0.11
        maxBytes = 120000
        latentBps = 150000
        chunkSize = 8000
    end

    if MultiStreamLastRequest[key] and (now - MultiStreamLastRequest[key]) < minDelay then return end
    MultiStreamLastRequest[key] = now

    exports['screenshot-basic']:requestClientScreenshot(targetId, {
        encoding = 'jpg',
        quality = quality,
        maxWidth = maxWidth
    }, function(err, data)
        if err then
            TriggerClientEvent('zyra_adminpanel:client:multiStreamFrame', src, targetId, nil, tostring(err))
            return
        end
        if not data or data == '' then
            TriggerClientEvent('zyra_adminpanel:client:multiStreamFrame', src, targetId, nil, 'captura vacía')
            return
        end
        if not GetPlayerName(src) then return end
        if not MultiStreamWatchers[src] or not MultiStreamWatchers[src][targetId] then return end

        -- Cortafuegos anti-crash. Si una escena sale demasiado pesada, se descarta
        -- este frame y se sigue con el siguiente, sin expulsar al admin.
        if #data > maxBytes then
            -- Frame demasiado pesado: se descarta en silencio para no provocar overflow ni parpadeos.
            return
        end

        local captureId = tostring(now) .. ':' .. tostring(math.random(100000, 999999))
        local total = math.ceil(#data / chunkSize)
        if total < 1 or total > 54 then return end

        for i = 1, total do
            local from = ((i - 1) * chunkSize) + 1
            local chunk = data:sub(from, from + chunkSize - 1)
            TriggerLatentClientEvent('zyra_adminpanel:client:multiStreamFrameChunk', src, latentBps, targetId, captureId,
                total, i, chunk)
        end
    end)
end)

RegisterNetEvent('zyra_adminpanel:server:multiStreamFrameResponse', function(adminSrc, image, errorMsg)
    local targetSrc = source
    adminSrc = tonumber(adminSrc)
    if not adminSrc or not GetPlayerName(adminSrc) then return end
    if not MultiStreamWatchers[adminSrc] or not MultiStreamWatchers[adminSrc][targetSrc] then return end

    -- Solo usar este evento para errores o respuestas pequeñas. Las capturas
    -- reales van troceadas por multiStreamFrameChunk para evitar el error:
    -- Serialization of the packet failed.
    if image and #tostring(image) > 50000 then return end
    TriggerClientEvent('zyra_adminpanel:client:multiStreamFrame', adminSrc, targetSrc, image, errorMsg)
end)

RegisterNetEvent('zyra_adminpanel:server:multiStreamFrameChunk', function(adminSrc, captureId, total, index, chunk)
    local targetSrc = source
    adminSrc = tonumber(adminSrc)
    total = tonumber(total)
    index = tonumber(index)
    if not adminSrc or not GetPlayerName(adminSrc) then return end
    if not MultiStreamWatchers[adminSrc] or not MultiStreamWatchers[adminSrc][targetSrc] then return end
    if type(captureId) ~= 'string' or type(chunk) ~= 'string' then return end
    if not total or not index or total < 1 or total > 90 or index < 1 or index > total then return end
    if #chunk > 8500 then return end

    -- Relay con latent event para no romper el límite de eventos reliable de FiveM.
    -- 32000 bps da más fluidez sin mandar paquetes grandes de golpe.
    TriggerLatentClientEvent('zyra_adminpanel:client:multiStreamFrameChunk', adminSrc, 85000, targetSrc, captureId, total,
        index, chunk)
end)

AddEventHandler('playerDropped', function()
    local src = source
    MultiStreamWatchers[src] = nil
    for _, watchers in pairs(MultiStreamWatchers) do
        watchers[src] = nil
    end
end)

-- Server Actions for Quick Menu (Blackout, BringAll, ReviveZone, HealZone, KickAll)
local isBlackoutActive = false
RegisterNetEvent('zyra_adminpanel:server:toggleBlackout', function()
    local src = source
    if not isAuthorized(src, 'blackout') then return end
    isBlackoutActive = not isBlackoutActive
    TriggerClientEvent('qb-weathersync:client:EnableBlackout', -1, isBlackoutActive)
    TriggerClientEvent('vSync:updateWeather', -1, isBlackoutActive and 'BLACKOUT' or 'EXTRASUNNY', isBlackoutActive)
    Bridge.Notify(src, 'Blackout del servidor: ' .. (isBlackoutActive and 'ACTIVADO' or 'DESACTIVADO'),
        isBlackoutActive and 'error' or 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:bringAll', function()
    local src = source
    if not isAuthorized(src, 'teleport') then return end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local coords = GetEntityCoords(ped)
    for _, pSrc in ipairs(GetPlayers()) do
        pSrc = tonumber(pSrc)
        if pSrc ~= src then
            local tPed = GetPlayerPed(pSrc)
            if tPed and tPed ~= 0 then
                SetEntityCoords(tPed, coords.x, coords.y, coords.z, false, false, false, false)
            end
        end
    end
    Bridge.Notify(src, 'Todos los jugadores han sido teletransportados a tu posición', 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:reviveZone', function(x, y, z, radius)
    local src = source
    if not isAuthorized(src, 'revive') then return end
    x, y, z, radius = tonumber(x), tonumber(y), tonumber(z), tonumber(radius or 50.0)
    if not x or not y or not z then return end
    for _, pSrc in ipairs(GetPlayers()) do
        pSrc = tonumber(pSrc)
        local tPed = GetPlayerPed(pSrc)
        if tPed and tPed ~= 0 then
            local c = GetEntityCoords(tPed)
            if #(vector3(x, y, z) - c) <= radius then
                TriggerClientEvent('zyra_adminpanel:client:forceHeal', pSrc)
                TriggerClientEvent('hospital:client:Revive', pSrc)
                TriggerClientEvent('esx_ambulancejob:revive', pSrc)
                TriggerClientEvent('wasabi_bridge:revive', pSrc)
            end
        end
    end
    Bridge.Notify(src, 'Jugadores revividos en el área', 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:healZone', function(x, y, z, radius)
    local src = source
    if not isAuthorized(src, 'heal') then return end
    x, y, z, radius = tonumber(x), tonumber(y), tonumber(z), tonumber(radius or 50.0)
    if not x or not y or not z then return end
    for _, pSrc in ipairs(GetPlayers()) do
        pSrc = tonumber(pSrc)
        local tPed = GetPlayerPed(pSrc)
        if tPed and tPed ~= 0 then
            local c = GetEntityCoords(tPed)
            if #(vector3(x, y, z) - c) <= radius then
                TriggerClientEvent('zyra_adminpanel:client:forceHeal', pSrc)
                TriggerClientEvent('hospital:client:Heal', pSrc)
                TriggerClientEvent('esx_basicneeds:healPlayer', pSrc)
            end
        end
    end
    Bridge.Notify(src, 'Jugadores curados en el área', 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:kickAll', function(reason)
    local src = source
    if not isAuthorized(src, 'kick') then return end
    reason = tostring(reason or 'Expulsión del servidor por mantenimiento')
    for _, pSrc in ipairs(GetPlayers()) do
        pSrc = tonumber(pSrc)
        if pSrc ~= src then
            DropPlayer(pSrc, reason)
        end
    end
    Bridge.Notify(src, 'Todos los jugadores han sido expulsados', 'error')
end)

local isPanicModeActive = false
RegisterNetEvent('zyra_adminpanel:server:panicMode', function()
    local src = source
    if not isAuthorized(src, 'freeze') then return end
    isPanicModeActive = not isPanicModeActive
    for _, pSrc in ipairs(GetPlayers()) do
        pSrc = tonumber(pSrc)
        if pSrc ~= src then
            FreezeEntityPosition(GetPlayerPed(pSrc), isPanicModeActive)
        end
    end
    Bridge.Notify(src, '⚡ MODO PÁNICO ' .. (isPanicModeActive and 'ACTIVADO: Jugadores congelados' or 'DESACTIVADO'),
        isPanicModeActive and 'error' or 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:flyingPunch', function(targetId, dx, dy, dz, power, up)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then return end
    targetId = tonumber(targetId)
    if not targetId or GetPlayerPing(targetId) <= 0 then return end
    TriggerClientEvent('zyra_adminpanel:client:flyingPunch', targetId, dx, dy, dz, power, up)
end)

RegisterNetEvent('zyra_adminpanel:server:yeetVehicle', function(netId, dx, dy, dz, power, up)
    local src = source
    local lic = getLicense(src)
    if not isAllowed(lic) then return end
    netId = tonumber(netId)
    if not netId then return end
    TriggerClientEvent('zyra_adminpanel:client:yeetVehicle', -1, netId, dx, dy, dz, power, up)
end)

local function isPlayerPed(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return false end
    for _, playerId in ipairs(GetPlayers()) do
        if GetPlayerPed(playerId) == ent then
            return true
        end
    end
    return false
end

local function safeDeleteEntity(ent)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return false end
    if isPlayerPed(ent) then return false end
    DeleteEntity(ent)
    return true
end

local function purgeAllVehicles()
    local count = 0
    for _, veh in ipairs(GetAllVehicles()) do
        if safeDeleteEntity(veh) then count = count + 1 end
    end
    return count
end

local function purgeAllPeds()
    local count = 0
    for _, ped in ipairs(GetAllPeds()) do
        if not isPlayerPed(ped) and safeDeleteEntity(ped) then
            count = count + 1
        end
    end
    return count
end

local function purgeAllProps()
    local count = 0
    for _, obj in ipairs(GetAllObjects()) do
        if safeDeleteEntity(obj) then count = count + 1 end
    end
    return count
end

local function clearAreaServer(x, y, z, radius, mode)
    local count = { vehicles = 0, peds = 0, props = 0 }
    local origin = vector3(x + 0.0, y + 0.0, z + 0.0)
    radius = tonumber(radius) or 30.0

    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and #(GetEntityCoords(veh) - origin) <= radius then
            if safeDeleteEntity(veh) then count.vehicles = count.vehicles + 1 end
        end
    end

    for _, ped in ipairs(GetAllPeds()) do
        if DoesEntityExist(ped) and not isPlayerPed(ped) and #(GetEntityCoords(ped) - origin) <= radius then
            if safeDeleteEntity(ped) then count.peds = count.peds + 1 end
        end
    end

    if mode == 'hard' then
        for _, obj in ipairs(GetAllObjects()) do
            if DoesEntityExist(obj) and #(GetEntityCoords(obj) - origin) <= radius then
                if safeDeleteEntity(obj) then count.props = count.props + 1 end
            end
        end
    end

    return count
end

RegisterNetEvent('zyra_adminpanel:server:purgeVehicles', function()
    local src = source
    if not isAuthorized(src, 'purge') then return end
    local count = purgeAllVehicles()
    TriggerClientEvent('zyra_adminpanel:client:clearLocalPickups', -1)
    Bridge.Notify(src, ('Purga de vehículos: %d eliminados en todo el servidor'):format(count), 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:purgePeds', function()
    local src = source
    if not isAuthorized(src, 'purge') then return end
    local count = purgeAllPeds()
    Bridge.Notify(src, ('Purga de PNJ: %d eliminados en todo el servidor'):format(count), 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:purgeProps', function()
    local src = source
    if not isAuthorized(src, 'purge') then return end
    local count = purgeAllProps()
    Bridge.Notify(src, ('Purga de props: %d eliminados en todo el servidor'):format(count), 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:clearArea', function(x, y, z, radius, mode)
    local src = source
    if not isAuthorized(src, 'purge') then return end
    x, y, z = tonumber(x), tonumber(y), tonumber(z)
    if not x or not y or not z then return end
    local count = clearAreaServer(x, y, z, radius, mode or 'soft')
    TriggerClientEvent('zyra_adminpanel:client:clearLocalArea', -1, x, y, z, radius, mode or 'soft')
    Bridge.Notify(src, ('Clear área (%sm): %d vehículos, %d peds, %d props'):format(
        tostring(radius or 0), count.vehicles, count.peds, count.props
    ), 'success')
end)

RegisterNetEvent('zyra_adminpanel:server:deleteNetEntity', function(netId)
    local src = source
    if not isAuthorized(src, 'purge') then return end
    netId = tonumber(netId)
    if not netId then return end
    local ent = NetworkGetEntityFromNetworkId(netId)
    if ent and ent ~= 0 and DoesEntityExist(ent) and not isPlayerPed(ent) then
        DeleteEntity(ent)
        Bridge.Notify(src, 'Entidad eliminada (servidor)', 'success')
    else
        Bridge.Notify(src, 'No se pudo eliminar la entidad en el servidor', 'error')
    end
end)

RegisterNetEvent('zyra_adminpanel:server:deleteAllVehicles', function()
    local src = source
    if not isAuthorized(src, 'purge') then return end
    local count = purgeAllVehicles()
    Bridge.Notify(src, ('Todos los vehículos del servidor eliminados (%d)'):format(count), 'success')
end)
