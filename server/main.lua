-- ═══════════════════════════════════════════════════════════════
--  SERVER | zyra_adminmenu — acciones + permisos + Discord/ban
-- ═══════════════════════════════════════════════════════════════

-- ── Permisos por nivel ─────────────────────────────────────────
local levelRank = { mod = 1, admin = 2, owner = 3 }

function AdminLevel(src)
    local lvl = nil
    if IsPlayerAceAllowed(src, Config.Perms.owner) then lvl = 'owner'
    elseif IsPlayerAceAllowed(src, Config.Perms.admin) then lvl = 'admin'
    elseif IsPlayerAceAllowed(src, Config.Perms.mod) then lvl = 'mod' end
    return lvl
end

local function canDo(src, action)
    local lvl = AdminLevel(src)
    if not lvl then return false end
    local need = Config.ActionLevel[action]
    if not need then return false end
    return levelRank[lvl] >= levelRank[need]
end

lib.callback.register('zyra_adminmenu:myLevel', function(src) return AdminLevel(src) end)

-- ── Discord webhook ────────────────────────────────────────────
function DiscordLog(title, description, isAC)
    if not Config.Discord.enabled then return end
    local hook = (isAC and Config.Discord.acWebhook ~= '' and Config.Discord.acWebhook) or Config.Discord.webhook
    if not hook or hook == '' then return end
    PerformHttpRequest(hook, function() end, 'POST', json.encode({
        username = Config.Discord.botName,
        embeds = {{
            title = title, description = description,
            color = isAC and Config.Discord.acColor or Config.Discord.color,
            footer = { text = ('Zyra Admin • %s'):format(os.date('%Y-%m-%d %H:%M:%S')) },
        }},
    }), { ['Content-Type'] = 'application/json' })
end

-- ── Datos para el panel ────────────────────────────────────────
lib.callback.register('zyra_adminmenu:getData', function(src)
    if not AdminLevel(src) then return {} end
    local players = {}
    for _, p in ipairs(Bridge.GetAllPlayers()) do
        players[#players + 1] = {
            id = p.src, name = p.name,
            job = Bridge.GetJob(p.src) or '-',
            isAdmin = AdminLevel(p.src) ~= nil,
        }
    end
    return {
        players = players,
        ac = { enabled = Config.AntiCheat.enabled, recent = GetRecentDetections and GetRecentDetections() or {} },
    }
end)

lib.callback.register('zyra_adminmenu:getCoords', function(src, targetId)
    if not AdminLevel(src) then return nil end
    local ped = GetPlayerPed(targetId)
    if not ped or ped == 0 then return nil end
    local c = GetEntityCoords(ped)
    return { x = c.x, y = c.y, z = c.z }
end)

-- ── Acciones ───────────────────────────────────────────────────
local function reviveTarget(target)
    TriggerClientEvent('zyra_adminmenu:notify', target, 'Has sido revivido', 'success')
    if GetResourceState('zyra_ems') == 'started' then
        exports.zyra_ems:RevivePlayer(target)
    else
        -- Fallback genérico
        local ped = GetPlayerPed(target)
        TriggerClientEvent('hospital:client:Revive', target)   -- QB
        TriggerClientEvent('esx_ambulancejob:revive', target)  -- ESX
    end
end

lib.callback.register('zyra_adminmenu:action', function(src, data)
    local act = data.act
    local target = tonumber(data.target)
    if not act or not canDo(src, act) then
        TriggerClientEvent('zyra_adminmenu:notify', src, Locale('no_perm'), 'error')
        return false
    end
    if act ~= 'announce' and act ~= 'clearworld' and (not target or not GetPlayerName(target)) then return false end

    local adminName = Bridge.GetName(src)

    if act == 'goto' then
        local c = GetEntityCoords(GetPlayerPed(target))
        exports.zyra_adminmenu:MarkTeleport(src)   -- TP legítimo: no sancionar
        TriggerClientEvent('zyra_adminmenu:teleport', src, { x = c.x, y = c.y, z = c.z })

    elseif act == 'bring' then
        local c = GetEntityCoords(GetPlayerPed(src))
        exports.zyra_adminmenu:MarkTeleport(target)   -- TP legítimo: no sancionar
        TriggerClientEvent('zyra_adminmenu:teleport', target, { x = c.x, y = c.y, z = c.z })

    elseif act == 'revive' then
        reviveTarget(target)

    elseif act == 'heal' then
        local ped = GetPlayerPed(target)
        SetEntityHealth(ped, GetEntityMaxHealth(ped))

    elseif act == 'freeze' then
        TriggerClientEvent('zyra_adminmenu:freeze', target, data.state ~= false)

    elseif act == 'kick' then
        DiscordLog('👢 Kick', ('**%s** expulsó a **%s**\nMotivo: %s'):format(adminName, Bridge.GetName(target), data.reason or '-'))
        DropPlayer(target, Locale('kick_msg', data.reason or Config.Ban.defaultReason))

    elseif act == 'warn' then
        TriggerClientEvent('zyra_adminmenu:notify', target, '⚠️ ' .. (data.reason or 'Aviso de un administrador'), 'error')
        DiscordLog('⚠️ Warn', ('**%s** avisó a **%s**: %s'):format(adminName, Bridge.GetName(target), data.reason or '-'))

    elseif act == 'setjob' then
        Bridge.SetJob(target, data.job or 'unemployed', tonumber(data.grade) or 0)

    elseif act == 'givemoney' then
        Bridge.AddMoney(target, math.floor(tonumber(data.amount) or 0), data.account or 'bank')

    elseif act == 'ban' then
        BanPlayer(src, target, data.reason, tonumber(data.minutes))

    elseif act == 'announce' then
        for _, p in ipairs(Bridge.GetAllPlayers()) do
            TriggerClientEvent('zyra_adminmenu:notify', p.src, '📢 ' .. (data.text or ''), 'inform')
        end

    elseif act == 'clearworld' then
        -- Señal a clientes para limpiar props/vehículos huérfanos
        TriggerClientEvent('zyra_adminmenu:clearWorld', -1)
    end

    MySQL.insert('INSERT INTO zyra_admin_logs (admin, action, target, detail) VALUES (?, ?, ?, ?)', {
        adminName, act, target and Bridge.GetName(target) or '-', data.reason or data.text or '' })
    return true
end)

-- ── Baneos ─────────────────────────────────────────────────────
local function collectIdentifiers(src)
    local ids = {}
    for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
        for _, want in ipairs(Config.Ban.identifiers) do
            if id:sub(1, #want) == want then ids[want] = id end
        end
    end
    return ids
end

function BanPlayer(adminSrc, target, reason, minutes)
    reason = reason or Config.Ban.defaultReason
    minutes = minutes or Config.AntiCheat.banMinutes or 0
    local banId = ('QCK-%s'):format(os.time() % 1000000)
    local ids = collectIdentifiers(target)
    local expire = minutes > 0 and (os.time() + minutes * 60) or 0

    MySQL.insert('INSERT INTO zyra_bans (ban_id, name, license, discord, ip, reason, banned_by, expire) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', {
        banId, Bridge.GetName(target), ids.license or '', ids.discord or '', ids.ip or '',
        reason, adminSrc and Bridge.GetName(adminSrc) or 'SISTEMA', expire })

    DiscordLog('🔨 Ban', ('**%s** baneado por **%s**\nMotivo: %s\nID: `%s`\nExpira: %s'):format(
        Bridge.GetName(target), adminSrc and Bridge.GetName(adminSrc) or 'anti-cheat',
        reason, banId, expire == 0 and 'nunca' or os.date('%Y-%m-%d %H:%M', expire)), not adminSrc)

    DropPlayer(target, Locale('ban_msg', reason, banId))
    return banId
end

-- Comprobación de ban al conectar
AddEventHandler('playerConnecting', function(name, setKick, deferrals)
    local src = source
    deferrals.defer()
    Wait(0)
    local ids = collectIdentifiers(src)
    local conditions, params = {}, {}
    for _, want in ipairs(Config.Ban.identifiers) do
        if ids[want] then conditions[#conditions + 1] = ('%s = ?'):format(want) params[#params + 1] = ids[want] end
    end
    if #conditions == 0 then deferrals.done() return end

    local row = MySQL.single.await(
        ('SELECT ban_id, reason, expire FROM zyra_bans WHERE (%s) ORDER BY id DESC LIMIT 1'):format(table.concat(conditions, ' OR ')),
        params)
    if row and (row.expire == 0 or row.expire > os.time()) then
        deferrals.done(('\n🦆 Estás baneado de este servidor.\nMotivo: %s\nID de ban: %s'):format(row.reason, row.ban_id))
    else
        deferrals.done()
    end
end)

-- Export para que el anti-cheat banee
exports('BanPlayer', function(target, reason, minutes)
    return BanPlayer(nil, target, reason, minutes)
end)
exports('DiscordLog', DiscordLog)
