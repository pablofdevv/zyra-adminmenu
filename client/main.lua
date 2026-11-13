-- ═══════════════════════════════════════════════════════════════
--  CLIENT | zyra_adminmenu — panel + acciones de cliente
-- ═══════════════════════════════════════════════════════════════

local isOpen = false
local noclip = false
local godmode = false
local spectating = nil

local function buildLabels()
    local L = {}
    for _, k in ipairs({ 'title','tab_players','tab_self','tab_server','tab_ac','search',
        'act_goto','act_bring','act_revive','act_heal','act_freeze','act_spectate','act_kick','act_ban',
        'act_setjob','act_money','act_warn','self_noclip','self_godmode','self_invisible','self_revive',
        'srv_announce','srv_clearworld','srv_weather','srv_time','reason','amount','confirm',
        'ac_status','ac_on','ac_off','ac_recent','ac_none' }) do L[k] = Locale(k) end
    return L
end

local function refresh()
    if not isOpen then return end
    SendNUIMessage({ action = 'data', data = lib.callback.await('zyra_adminmenu:getData', false) })
end

local function open()
    local level = lib.callback.await('zyra_adminmenu:myLevel', false)
    if not level then Bridge.Notify(Locale('no_perm'), 'error') return end
    if isOpen then return end
    isOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', labels = buildLabels(), level = level,
        data = lib.callback.await('zyra_adminmenu:getData', false) })
end

RegisterCommand(Config.Command, open, false)
lib.addKeybind({ name = 'zyra_admin', description = 'Panel Admin', defaultKey = Config.Keybind, onReleased = open })

RegisterNUICallback('close', function(_, cb) isOpen = false SetNuiFocus(false, false) cb('ok') end)

RegisterNUICallback('action', function(data, cb)
    lib.callback.await('zyra_adminmenu:action', false, data)
    refresh()
    cb('ok')
end)

RegisterNUICallback('self', function(data, cb)
    local kind = data.kind
    if kind == 'noclip' then
        noclip = not noclip
        SetEntityInvincible(cache.ped, noclip)
    elseif kind == 'godmode' then
        godmode = not godmode
        SetEntityInvincible(cache.ped, godmode)
    elseif kind == 'invisible' then
        SetEntityVisible(cache.ped, not IsEntityVisible(cache.ped), false)
    elseif kind == 'revive' then
        lib.callback.await('zyra_adminmenu:action', false, { act = 'revive', target = GetPlayerServerId(PlayerId()) })
    end
    cb('ok')
end)

-- Noclip loop
CreateThread(function()
    local speed = 1.0
    while true do
        if noclip then
            Wait(0)
            local ped = cache.ped
            SetEntityCollision(ped, false, false)
            local coords = GetEntityCoords(ped)
            local x, y, z = coords.x, coords.y, coords.z
            local dx, dy = 0.0, 0.0
            speed = IsControlPressed(0, 21) and 3.0 or 1.0   -- shift = rápido
            if IsControlPressed(0, 32) then dy = speed end
            if IsControlPressed(0, 33) then dy = -speed end
            if IsControlPressed(0, 34) then dx = -speed end
            if IsControlPressed(0, 35) then dx = speed end
            if IsControlPressed(0, 44) then z = z + speed end
            if IsControlPressed(0, 46) then z = z - speed end
            local rad = math.rad(GetEntityHeading(ped))
            local nx = x - dx * math.cos(rad) - dy * math.sin(rad)
            local ny = y - dx * math.sin(rad) + dy * math.cos(rad)
            SetEntityCoordsNoOffset(ped, nx, ny, z, true, true, true)
        else
            Wait(500)
            SetEntityCollision(cache.ped, true, true)
        end
    end
end)

RegisterNetEvent('zyra_adminmenu:teleport', function(coords)
    SetEntityCoords(cache.ped, coords.x, coords.y, coords.z, false, false, false, false)
end)
RegisterNetEvent('zyra_adminmenu:freeze', function(state)
    FreezeEntityPosition(cache.ped, state)
end)
RegisterNetEvent('zyra_adminmenu:notify', function(msg, type)
    Bridge.Notify(msg, type or 'inform')
end)

RegisterNUICallback('spectate', function(data, cb)
    cb('ok')
    local targetId = tonumber(data.target)
    local coords = lib.callback.await('zyra_adminmenu:getCoords', false, targetId)
    if not coords then return end
    isOpen = false SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    spectating = targetId
    DoScreenFadeOut(400) Wait(500)
    local ped = cache.ped
    FreezeEntityPosition(ped, true) SetEntityVisible(ped, false, false)
    local target = GetPlayerFromServerId(targetId)
    if target ~= -1 then NetworkSetInSpectatorMode(true, GetPlayerPed(target)) end
    DoScreenFadeIn(400)
    Bridge.Notify('Espectando ID ' .. targetId .. ' — F10 para salir', 'inform')
end)

lib.addKeybind({ name = 'zyra_spectate_off', description = 'Salir de spectate', defaultKey = 'F10', onReleased = function()
    if not spectating then return end
    spectating = nil
    NetworkSetInSpectatorMode(false, cache.ped)
    FreezeEntityPosition(cache.ped, false) SetEntityVisible(cache.ped, true, false)
end })

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)


-- PRUEBA DEL ESCUDO: spawner de vehículos estilo menú de cheats
RegisterNetEvent('zyra_adminmenu:acTest', function(n)
    CreateThread(function()
        lib.notify({ description = ('🧪 Prueba del escudo: creando %d vehículos...'):format(n), type = 'warning' })
        local model = `blista`
        lib.requestModel(model, 5000)
        local base = GetEntityCoords(cache.ped)
        for i = 1, n do
            local ang = (i * 137) % 360 * 0.0174533
            local dist = 6.0 + math.floor(i / 8) * 4.0
            local x = base.x + math.cos(ang) * dist
            local y = base.y + math.sin(ang) * dist
            local veh = CreateVehicle(model, x, y, base.z + 0.5, 0.0, true, false)
            if veh and veh ~= 0 then
                SetVehicleOnGroundProperly(veh)
            end
            Wait(120)
        end
        SetModelAsNoLongerNeeded(model)
    end)
end)
