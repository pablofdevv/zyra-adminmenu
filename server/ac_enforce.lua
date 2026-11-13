-- ═══════════════════════════════════════════════════════════════
--  SERVER | zyra_adminmenu — ENFORCEMENT de la extensión del panel
--  Aplica in-game las secciones nuevas del centro de configuración:
--    · Armas  (give/remove weapon, lista negra, damage mod, fuego)
--    · Tipos de explosión/proyectil (bloqueados / permitidos)
--    · Spawns (modelos bloqueados, lista blanca estricta, límites)
--    · Registrar en consola (ZyraAC_Log por categoría)
--    · Gestión de conexión (Discord, alfanumérico, XSS, duplicación)
--  Lee los ajustes vía ZyraAC_Setting / ZyraAC_List (ac_config.lua)
--  y sanciona con el export Flag del motor (anticheat.lua).
-- ═══════════════════════════════════════════════════════════════

if Config.UseZyraAnticheat == false or not (Config.AntiCheat and Config.AntiCheat.enabled) then
    return
end

-- ── Helpers puente ─────────────────────────────────────────────
local function acSet(key)
    if _G.ZyraAC_Setting then return ZyraAC_Setting(key) end
    return nil
end
local function acListOf(key)
    if _G.ZyraAC_List then return ZyraAC_List(key) or {} end
    return {}
end
local function acThreshold(key, fallback)
    if _G.ZyraAC_Threshold then
        local v = ZyraAC_Threshold(key)
        if v ~= nil then return v end
    end
    return fallback
end
local function Flag(src, reason, opts)
    exports.zyra_adminmenu:Flag(src, reason, opts or {})
end
local function u32(h) return h & 0xFFFFFFFF end

-- ── Registro en consola por categoría (Ajustes → Registrar) ────
function ZyraAC_Log(cat, msg)
    if _G.ZyraAC_Setting and ZyraAC_Setting('log_' .. cat) == false then return end
    print(('[zyra_ac][%s] %s'):format(cat, msg))
end
_G.ZyraAC_Log = ZyraAC_Log

-- ── Exención local (admin + gracia al conectar) para CancelEvent ─
local enfJoin = {}
AddEventHandler('playerJoining', function() enfJoin[source] = os.time() end)
RegisterNetEvent('zyra_adminmenu:server:playerLoaded', function(loadedSource) enfJoin[tonumber(loadedSource) or source] = os.time() end)
AddEventHandler('playerDropped', function() enfJoin[source] = nil end)
local function enfExempt(src)
    -- Modo prueba del escudo (/actest): el admin se expone a propósito
    if _G.ZyraAC_InTest and ZyraAC_InTest(src) then return false end
    if _G.AdminLevel and AdminLevel(src) then return true end
    local jt = enfJoin[src]
    if not jt then enfJoin[src] = os.time() return true end
    if (os.time() - jt) < ((Config.AntiCheat and Config.AntiCheat.graceSeconds) or 90) then return true end
    return false
end

-- ═══════════════════════════════════════════════════════════════
--  Cachés de listas (se refrescan del estado del panel cada 8 s)
-- ═══════════════════════════════════════════════════════════════
local blockedModelSet, whitelistModelSet = {}, {}
local weaponBlSet = {}
local explBlockSet, explAllowSet = {}, {}

local function rebuildModels()
    blockedModelSet, whitelistModelSet = {}, {}
    for _, m in ipairs(acListOf('blockedModels')) do blockedModelSet[u32(GetHashKey(tostring(m)))] = true end
    for _, m in ipairs(acListOf('whitelistModels')) do whitelistModelSet[u32(GetHashKey(tostring(m)))] = true end
end

local function rebuildWeapons()
    weaponBlSet = {}
    for _, w in ipairs(acListOf('weaponBlacklist')) do
        local s = tostring(w)
        local hash = (s:sub(1, 2) == '0x') and tonumber(s) or GetHashKey(s)
        if hash then weaponBlSet[u32(hash)] = true end
    end
end

local function rebuildExpl()
    explBlockSet, explAllowSet = {}, {}
    -- Tipos ya cubiertos por el guard clásico de explosiones (evitar doble sanción)
    local classic = {}
    for _, t in ipairs((Config.AntiCheat.explosions and Config.AntiCheat.explosions.blacklist) or {}) do
        classic[tonumber(t)] = true
    end
    for _, id in ipairs(acListOf('explBlocked')) do
        local n = tonumber(id)
        if n and not classic[n] then explBlockSet[n] = true end
    end
    for _, id in ipairs(acListOf('explAllowed')) do
        local n = tonumber(id)
        if n then explAllowSet[n] = true end
    end
end

CreateThread(function()
    Wait(2500)
    while true do
        rebuildModels(); rebuildWeapons(); rebuildExpl()
        Wait(8000)
    end
end)

-- ═══════════════════════════════════════════════════════════════
--  ARMAS
-- ═══════════════════════════════════════════════════════════════
-- Anti Give Weapon
AddEventHandler('giveWeaponEvent', function(sender)
    local src = tonumber(sender)
    if not src or src <= 0 then return end
    if acSet('weap_antiGiveWeapon') ~= true or enfExempt(src) then return end
    CancelEvent()
    ZyraAC_Log('weapons', ('giveWeaponEvent bloqueado (%s)'):format(GetPlayerName(src) or src))
    Flag(src, 'Give Weapon ilegal (giveWeaponEvent)', { alertOnly = true })
end)

-- Anti Remove Weapon
AddEventHandler('removeWeaponEvent', function(sender)
    local src = tonumber(sender)
    if not src or src <= 0 then return end
    if acSet('weap_antiRemoveWeapon') ~= true or enfExempt(src) then return end
    CancelEvent()
    ZyraAC_Log('weapons', ('removeWeaponEvent bloqueado (%s)'):format(GetPlayerName(src) or src))
    Flag(src, 'Remove Weapon ilegal (removeWeaponEvent)', { alertOnly = true })
end)

-- Anti Illegal Weapons (lista negra) + Anti Damage Modifier
AddEventHandler('weaponDamageEvent', function(sender, data)
    local src = tonumber(sender)
    if not src or src <= 0 or enfExempt(src) then return end
    local wt = data and data.weaponType
    if wt and acSet('weap_antiIllegalWeap') == true and weaponBlSet[u32(wt)] then
        CancelEvent()
        ZyraAC_Log('weapons', ('Arma en lista negra usada (%s)'):format(GetPlayerName(src) or src))
        Flag(src, 'Arma en lista negra', { detKey = 'forbiddenweap' })
        return
    end
    if acSet('weap_antiDamageMod') == true and data and data.overrideDefaultDamage then
        local dmgMax = tonumber(acThreshold('weaponDamageMax', 600)) or 600
        if (tonumber(data.weaponDamage) or 0) > dmgMax then
            CancelEvent()
            Flag(src, ('Modificador de daño (%s > %s)'):format(data.weaponDamage, dmgMax), { alertOnly = true })
        end
    end
end)

-- Anti Fire (abuso del evento de fuego)
AddEventHandler('fireEvent', function(sender, data)
    local src = tonumber(sender)
    if not src or src <= 0 then return end
    if acSet('weap_antiFire') ~= true or enfExempt(src) then return end
    local n = 0
    if type(data) == 'table' and data.fires then for _ in pairs(data.fires) do n = n + 1 end end
    local fireMax = tonumber(acThreshold('fireMaxPerEvent', 25)) or 25
    if n > fireMax then
        CancelEvent()
        Flag(src, ('Abuso de fuego (%s focos)'):format(n), { alertOnly = true })
    end
end)

-- ═══════════════════════════════════════════════════════════════
--  TIPOS DE EXPLOSIÓN / PROYECTIL (bloqueados / permitidos)
-- ═══════════════════════════════════════════════════════════════
AddEventHandler('explosionEvent', function(sender, ev)
    local src = tonumber(sender)
    if not src or src <= 0 or enfExempt(src) then return end
    local t = ev and ev.explosionType
    if t == nil then return end
    if explBlockSet[t] then
        CancelEvent()
        ZyraAC_Log('explosions', ('Explosión bloqueada tipo %s (%s)'):format(t, GetPlayerName(src) or src))
        Flag(src, ('Explosión bloqueada (tipo %s)'):format(t), { detKey = 'explosions' })
        return
    end
    if next(explAllowSet) ~= nil and not explAllowSet[t] then
        CancelEvent()
        ZyraAC_Log('explosions', ('Explosión no permitida tipo %s (%s)'):format(t, GetPlayerName(src) or src))
        Flag(src, ('Explosión no permitida (tipo %s)'):format(t), { detKey = 'explosions' })
    end
end)

-- ═══════════════════════════════════════════════════════════════
--  SPAWNS Y ENTIDADES (bloqueados / lista blanca estricta / límites)
-- ═══════════════════════════════════════════════════════════════
local spawnCounts = { [1] = {}, [2] = {}, [3] = {} }   -- ped / vehículo / objeto

local function spawnLimit(etype)
    if etype == 1 then return tonumber(acSet('spawn_ped_max')) or 0, tonumber(acSet('spawn_ped_win')) or 5 end
    if etype == 2 then return tonumber(acSet('spawn_veh_max')) or 0, tonumber(acSet('spawn_veh_win')) or 5 end
    if etype == 3 then return tonumber(acSet('spawn_obj_max')) or 0, tonumber(acSet('spawn_obj_win')) or 5 end
    return 0, 5
end
local function spawnAction()
    local a = acSet('spawn_action')
    if a == 'ban' or a == 'kick' or a == 'log' or a == 'alert' then return a end
    return 'ban'
end
local function logCatFor(etype)
    return (etype == 1 and 'peds') or (etype == 2 and 'vehicles') or 'objects'
end

AddEventHandler('entityCreating', function(entity)
    if GetEntityPopulationType(entity) ~= 7 then return end   -- solo entidades de script
    local owner = NetworkGetEntityOwner(entity)
    if not owner or owner <= 0 or enfExempt(owner) then return end
    local etype = GetEntityType(entity)
    if etype < 1 or etype > 3 then return end
    local model = u32(GetEntityModel(entity))

    -- Modelos bloqueados → denegar siempre
    if blockedModelSet[model] then
        CancelEvent()
        ZyraAC_Log(logCatFor(etype), ('Modelo bloqueado spawneado (%s)'):format(GetPlayerName(owner) or owner))
        ZyraAC_Log('blockedent', ('Entidad bloqueada (modelo %s)'):format(model))
        Flag(owner, 'Modelo bloqueado spawneado', { action = spawnAction(), detKey = 'entityspam' })
        return
    end

    -- Lista blanca estricta → solo lo permitido
    if acSet('spawn_strict') == true and not whitelistModelSet[model] then
        CancelEvent()
        ZyraAC_Log(logCatFor(etype), ('Spawn fuera de lista blanca (%s)'):format(GetPlayerName(owner) or owner))
        Flag(owner, 'Spawn fuera de lista blanca (modo estricto)', { action = spawnAction(), detKey = 'entityspam' })
        return
    end

    -- Límite por tipo y ventana de tiempo
    local maxN, win = spawnLimit(etype)
    if maxN and maxN > 0 then
        local tbl = spawnCounts[etype]
        local now = os.time()
        local e = tbl[owner]
        if not e or (now - e.start) >= win then
            tbl[owner] = { count = 1, start = now }
        else
            e.count = e.count + 1
            if e.count > maxN then
                e.count = 0
                ZyraAC_Log(logCatFor(etype), ('Límite de spawn superado (%s)'):format(GetPlayerName(owner) or owner))
                Flag(owner, ('Spawn masivo (>%s en %ss)'):format(maxN, win), { action = spawnAction(), detKey = 'entityspam' })
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local s = source
    spawnCounts[1][s] = nil spawnCounts[2][s] = nil spawnCounts[3][s] = nil
end)

-- ═══════════════════════════════════════════════════════════════
--  GESTIÓN DE CONEXIÓN (Discord / alfanumérico / XSS / duplicación)
-- ═══════════════════════════════════════════════════════════════
AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
    local src = source
    local needDiscord = acSet('reqDiscord') == true
    local needAlnum   = acSet('reqAlnum') == true
    local needXss     = acSet('antiXss') ~= false
    local needDup     = acSet('antiConnDup') ~= false
    if not (needDiscord or needAlnum or needXss or needDup) then return end

    local ids = {}
    for i = 0, GetNumPlayerIdentifiers(src) - 1 do ids[#ids + 1] = GetPlayerIdentifier(src, i) end

    local function reject(msg)
        setKickReason('🛡️ ' .. msg)
        ZyraAC_Log('connections', ('Conexión rechazada (%s): %s'):format(name or '???', msg))
        CancelEvent()
    end

    if needXss and (tostring(name):find('[<>]') or tostring(name):lower():find('script')) then
        return reject('Nombre inválido.')
    end
    if needAlnum and tostring(name):find('[^%w%s_%-%[%]%.]') then
        return reject('Tu nombre contiene caracteres no permitidos.')
    end
    if needDiscord then
        local hasDiscord = false
        for _, id in ipairs(ids) do if id:find('discord:') then hasDiscord = true break end end
        if not hasDiscord then return reject('Debes tener Discord abierto y vinculado para entrar.') end
    end
    if needDup then
        local myLicense
        for _, id in ipairs(ids) do if id:sub(1, 8) == 'license:' then myLicense = id break end end
        if myLicense then
            for _, pid in ipairs(GetPlayers()) do
                local p = tonumber(pid)
                if p and p ~= src then
                    for i = 0, GetNumPlayerIdentifiers(p) - 1 do
                        if GetPlayerIdentifier(p, i) == myLicense then
                            return reject('Ya hay una sesión con tu cuenta conectada.')
                        end
                    end
                end
            end
        end
    end
    ZyraAC_Log('connections', ('Conexión permitida: %s'):format(name or '???'))
end)

AddEventHandler('playerDropped', function()
    ZyraAC_Log('connections', ('%s se desconectó'):format(GetPlayerName(source) or source))
end)

-- ── Logs de sistema / recursos ─────────────────────────────────
AddEventHandler('onResourceStop', function(res)
    ZyraAC_Log('resourcestop', ('Recurso detenido: %s'):format(res))
end)

CreateThread(function()
    Wait(1500)
    ZyraAC_Log('system', 'Enforcement de la extensión del panel cargado (Armas · Spawns · Logs · Conexión)')
    -- print('[zyra_adminmenu] ^2Enforcement de la extensión del anti-cheat activo^0')
end)
