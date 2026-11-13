-- ═══════════════════════════════════════════════════════════════
--  CLIENT | zyra_adminmenu — sensores para el anti-cheat
--  Solo reporta datos; TODA la decisión se toma en el servidor.
-- ═══════════════════════════════════════════════════════════════

if not Config.UseZyraAnticheat or not Config.AntiCheat.enabled then return end

-- Reporte periódico de salud/armadura/posición (el server valida saltos)
CreateThread(function()
    while true do
        Wait(Config.AntiCheat.teleportGuard.interval or 3000)
        local ped = PlayerPedId()
        if ped and ped ~= 0 and not IsEntityDead(ped) then
            local coords = GetEntityCoords(ped)
            TriggerServerEvent('zyra_adminmenu:report', {
                health = GetEntityHealth(ped),
                armor = GetPedArmour(ped),
                x = coords.x, y = coords.y, z = coords.z,
                inVeh = IsPedInAnyVehicle(ped, false),
            })
        end
    end
end)

-- Detección local de explosiones (owner) → el server contrasta
AddEventHandler('CEventNetworkEntityDamage', function() end)   -- placeholder de extensibilidad

-- ═══════════════════════════════════════════════════════════════
--  SENSORES HEURÍSTICOS (solo reportan; el server decide y solo ALERTA)
--  Filosofía: nunca kickear por esto, son indicios para el panel.
-- ═══════════════════════════════════════════════════════════════

-- 1) GODMODE: recibir daño repetidamente sin perder salud
if Config.AntiCheat.combat and Config.AntiCheat.combat.godmode then
    CreateThread(function()
        local lastHealth, hitsSinceDrop = 200, 0
        while true do
            Wait(2000)
            local ped = PlayerPedId()
            if ped ~= 0 and not IsEntityDead(ped) then
                local hp = GetEntityHealth(ped)
                if HasEntityBeenDamagedByAnyPed(ped) or HasEntityBeenDamagedByAnyVehicle(ped) or HasEntityBeenDamagedByWeapon(ped, 0, 2) then
                    if hp >= lastHealth and hp >= 200 then
                        hitsSinceDrop = hitsSinceDrop + 1
                        if hitsSinceDrop >= 5 then
                            hitsSinceDrop = 0
                            TriggerServerEvent('zyra_adminmenu:acSuspect', 'godmode')
                        end
                    else
                        hitsSinceDrop = 0
                    end
                    ClearEntityLastDamageEntity(ped)
                end
                lastHealth = hp
            end
        end
    end)
end

-- 2) MUNICIÓN INFINITA: disparar mucho sin que baje el cargador
if Config.AntiCheat.combat and Config.AntiCheat.combat.infiniteAmmo then
    CreateThread(function()
        local lastAmmo, shots = -1, 0
        while true do
            Wait(1500)
            local ped = PlayerPedId()
            if ped ~= 0 and IsPedShooting(ped) then
                local _, ammo = GetAmmoInClip(ped, GetSelectedPedWeapon(ped))
                if lastAmmo >= 0 and ammo >= lastAmmo and ammo > 0 then
                    shots = shots + 1
                    if shots >= 20 then
                        shots = 0
                        TriggerServerEvent('zyra_adminmenu:acSuspect', 'infammo')
                    end
                else
                    shots = 0
                end
                lastAmmo = ammo
            end
        end
    end)
end

-- 3) SPEEDHACK: velocidad a pie imposible
if Config.AntiCheat.movement and Config.AntiCheat.movement.speedHack then
    CreateThread(function()
        while true do
            Wait(2000)
            local ped = PlayerPedId()
            if ped ~= 0 and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) then
                local spd = GetEntitySpeed(ped)
                if spd > (Config.AntiCheat.movement.maxRunSpeed or 12.0) then
                    TriggerServerEvent('zyra_adminmenu:acSuspect', 'speedhack')
                end
            end
        end
    end)
end

-- ═══════════════════════════════════════════════════════════════
--  ANTI-DUMP (cliente) — sensores; el servidor decide y sanciona
--  · Detecta globals típicos de ejecutores/dumpers conocidos.
--  · Comprueba la integridad del panel (checksum de html/*).
--  Filosofía: solo reporta; nada de decisiones en cliente.
-- ═══════════════════════════════════════════════════════════════

-- 1) Escaneo de globals de ejecutores/dumpers conocidos (conservador)
CreateThread(function()
    Wait(8000)
    local suspects = {
        'DumpResources', 'dumpResources', 'ResourceDumper', 'LuaDumper',
        'nachov', 'NachoV', '__dump', 'dumpAllEvents', 'eulen', 'Eulen',
        'redEngine', 'RedEngineLoaded', 'lynxMenu', 'Tsunami_Menu',
    }
    while true do
        for _, g in ipairs(suspects) do
            local ok, val = pcall(function() return _G[g] end)
            if ok and val ~= nil then
                TriggerServerEvent('zyra_adminmenu:acDump', g)
                break
            end
        end
        Wait(20000)
    end
end)

-- 2) Integridad del panel: mismo djb2 que el servidor sobre html/*
local function zyraIntegrity()
    local acc = 0
    local files = { 'html/index.html', 'html/app.js', 'html/style.css' }
    for _, f in ipairs(files) do
        local raw = LoadResourceFile(GetCurrentResourceName(), f)
        if raw then
            local h = 5381
            local step = math.max(1, math.floor(#raw / 4096))
            local i = 1
            while i <= #raw do
                h = (h * 33 + string.byte(raw, i)) % 2147483647
                i = i + step
            end
            acc = (acc + h + #raw) % 2147483647
        end
    end
    return tostring(acc)
end

CreateThread(function()
    Wait(12000)
    local token = zyraIntegrity()
    TriggerServerEvent('zyra_adminmenu:acIntegrityReport', token)
end)
