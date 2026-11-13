-- ═══════════════════════════════════════════════════════════════
--  SERVER | zyra_adminmenu — ANTI-DUMP / protección del recurso
--  Capa server-side contra volcado/robo del recurso:
--    · Bloquea recursos "dumper" conocidos al arrancar.
--    · Sanciona el disparo de eventos típicos de dumpers/menús.
--    · Recibe el sensor cliente (zyra_adminmenu:acDump) y sanciona.
--    · Sirve un token de integridad para el anti-tamper del panel.
--  Honesto: sube mucho el listón, pero ningún anti-dump de script es
--  100% infalible. Combínalo con un anti-cheat externo si lo necesitas.
-- ═══════════════════════════════════════════════════════════════

if Config.UseZyraAnticheat == false or not (Config.AntiCheat and Config.AntiCheat.enabled) then
    return
end

local function acSet(key)
    if _G.ZyraAC_Setting then return ZyraAC_Setting(key) end
    return nil
end
local function acListOf(key)
    if _G.ZyraAC_List then return ZyraAC_List(key) or {} end
    return {}
end
local function acLog(cat, msg)
    if _G.ZyraAC_Log then ZyraAC_Log(cat, msg) else print(('[zyra_ac][%s] %s'):format(cat, msg)) end
end
local function isAdmin(src)
    return _G.AdminLevel and AdminLevel(src) ~= nil
end

-- Acción ante un intento de dump (respeta "solo expulsar" y modo desarrollo del panel)
local function dumpSanction(src, reason)
    if not src or src <= 0 then return end
    local action = (acSet('antiDumpKickOnly') == true) and 'kick' or 'ban'
    acLog('system', ('ANTI-DUMP: %s → %s | %s'):format(GetPlayerName(src) or src, action, reason))
    if _G.exports and exports.zyra_adminmenu then
        exports.zyra_adminmenu:Flag(src, ('[Anti-Dump] %s'):format(reason), { action = action, detKey = 'luainjection' })
    end
    if _G.DiscordLog then
        DiscordLog('🧯 Anti-Dump', ('**%s** (ID %s)\nIntento de volcado/robo: %s'):format(GetPlayerName(src) or '???', src, reason), true)
    end
end

-- ═══ 1) BLOQUEO DE RECURSOS DUMPER AL ARRANCAR ═════════════════
local function isDumperName(res)
    res = tostring(res):lower()
    if res == GetCurrentResourceName() then return false end
    -- built-in del catálogo + extras del panel
    local names = {}
    for _, n in ipairs(ZyraAC.DumperResources or {}) do names[#names + 1] = tostring(n):lower() end
    for _, n in ipairs(acListOf('dumperResources')) do names[#names + 1] = tostring(n):lower() end
    for _, n in ipairs(names) do
        if res == n or res:find(n, 1, true) then return true end
    end
    return false
end

AddEventHandler('onResourceStarting', function(res)
    if acSet('antiDump') == false or acSet('antiDumpResources') == false then return end
    if isDumperName(res) then
        CancelEvent()   -- impide que arranque
        acLog('system', ('ANTI-DUMP: recurso dumper bloqueado al arrancar → %s'):format(res))
        if _G.DiscordLog then
            DiscordLog('🧯 Anti-Dump', ('Recurso *dumper* bloqueado al arrancar: `%s`'):format(res), true)
        end
    end
end)

-- ═══ 2) EVENTOS TÍPICOS DE DUMPERS / MENÚS ═════════════════════
local function registerDumpEvent(ev)
    AddEventHandler(ev, function()
        local src = source
        if not src or src <= 0 then return end
        if acSet('antiDump') == false or acSet('antiDumpEvents') == false then return end
        if isAdmin(src) then return end
        dumpSanction(src, ('Evento de dumper/menú: %s'):format(ev))
    end)
    RegisterNetEvent(ev)
end

CreateThread(function()
    Wait(2500)
    for _, ev in ipairs(ZyraAC.DumperEvents or {}) do registerDumpEvent(ev) end
    for _, ev in ipairs(acListOf('dumperEvents')) do registerDumpEvent(ev) end
end)

-- ═══ 3) SENSOR CLIENTE → SANCIÓN ═══════════════════════════════
-- El cliente (protect.lua) detecta ejecutores/dumpers conocidos y reporta.
RegisterNetEvent('zyra_adminmenu:acDump', function(kind)
    local src = source
    if not src or src <= 0 then return end
    if acSet('antiDump') == false then return end
    if isAdmin(src) then return end
    dumpSanction(src, ('Herramienta de dump/exec detectada (%s)'):format(tostring(kind or 'desconocida')))
end)

-- ═══ 4) INTEGRIDAD DEL PANEL (anti-tamper) ═════════════════════
-- Checksum de los archivos del panel calculado en el servidor al cargar.
-- El cliente pide el token y compara con el suyo; si no cuadra, el panel
-- fue modificado/repackado (posible leak) → se registra.
local integrityToken = nil
local function computeIntegrity()
    local acc = 0
    for _, f in ipairs({ 'html/index.html', 'html/app.js', 'html/style.css' }) do
        local raw = LoadResourceFile(GetCurrentResourceName(), f)
        if raw then
            -- hash simple y estable (djb2) sobre longitud + contenido muestreado
            local h = 5381
            local step = math.max(1, math.floor(#raw / 4096))
            for i = 1, #raw, step do
                h = (h * 33 + raw:byte(i)) % 2147483647
            end
            acc = (acc + h + #raw) % 2147483647
        end
    end
    return tostring(acc)
end

CreateThread(function()
    Wait(1000)
    integrityToken = computeIntegrity()
    acLog('system', ('Anti-Dump activo (integridad %s)'):format(integrityToken))
end)

RegisterNetEvent('zyra_adminmenu:acIntegrityReport', function(clientToken)
    local src = source
    if acSet('antiDump') == false or acSet('antiDumpIntegrity') == false then return end
    if not integrityToken then return end
    if tostring(clientToken) ~= integrityToken then
        acLog('system', ('ANTI-DUMP: integridad del panel NO coincide (%s) para %s'):format(tostring(clientToken), GetPlayerName(src) or src))
        if _G.DiscordLog then
            DiscordLog('🧯 Anti-Dump', ('Integridad del panel alterada para **%s** (ID %s). Posible repack/leak.'):format(GetPlayerName(src) or '???', src), true)
        end
        -- Solo registro/alerta: no baneamos por esto (evita falsos positivos por CDN/caché)
    end
end)

-- El cliente pide el token de integridad de referencia
RegisterNetEvent('zyra_adminmenu:acGetIntegrity', function()
    local src = source
    if integrityToken then
        TriggerClientEvent('zyra_adminmenu:acIntegrityToken', src, integrityToken)
    end
end)
