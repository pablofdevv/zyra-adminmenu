local QBCore = QBCore

local nuiOpen = false

-- forward decl (used by noclip to close the UI)
local setNui

-- Noclip state
local noclipEnabled = false
local noclipSpeed = 1.0
local noclipScaleform = nil
local noclipPrevCamMode = nil

-- Tags (overhead IDs + health bar)
local tagsEnabled = false

-- Quick access menu + binds
local quickMenuOpen = false
local invisibilityEnabled = false
local godmodeEnabled = false
local nightvisionEnabled = false
local thermalvisionEnabled = false
local superjumpEnabled = false
local infammoEnabled = false
local showcoordsEnabled = false
local speedboostMult = 1.0
local streamerModeEnabled = false
local infstaminaEnabled = false
local nofalldamageEnabled = false
local enginealwaysonEnabled = false
local headlightEnabled = false
local inspectorEnabled = false
local skeletonPlayersEnabled = false
local skeletonNpcsEnabled = false
local aimbotEnabled = false
local flyingPunchEnabled = false
local yeetCarsEnabled = false
local lastTpCoords = nil
local quickBinds = {
    noclip = (Config.QuickAccessDefaultBinds and Config.QuickAccessDefaultBinds.noclip) or 'N',
    invisibility = (Config.QuickAccessDefaultBinds and Config.QuickAccessDefaultBinds.invisibility) or 'I',
    deletecar = (Config.QuickAccessDefaultBinds and Config.QuickAccessDefaultBinds.deletecar) or 'X'
}

-- Native gamer tags (anchors perfectly to head like the vanilla player nameplates)
local gamerTags = {}

local function removeAllGamerTags()
    for ply, tag in pairs(gamerTags) do
        if tag and IsMpGamerTagActive(tag) then
            RemoveMpGamerTag(tag)
        end
        gamerTags[ply] = nil
    end
end

local function removeGamerTag(ply)
    local tag = gamerTags[ply]
    if tag and IsMpGamerTagActive(tag) then
        RemoveMpGamerTag(tag)
    end
    gamerTags[ply] = nil
end

local function ensureGamerTag(ply, ped)
    if gamerTags[ply] and IsMpGamerTagActive(gamerTags[ply]) then
        return gamerTags[ply]
    end

    local sid = GetPlayerServerId(ply)
    local name = GetPlayerName(ply) or 'Unknown'
    local label = string.format('[%s] %s', sid, name)

    -- Create a native-style overhead tag (sticks to head like the vanilla UI)
    local tag = CreateFakeMpGamerTag(ped, label, false, false, '', 0)
    gamerTags[ply] = tag

    -- 0 = name, 2 = health/armor bar (native MP gamer tag component)
    -- We use the native health bar so it stays perfectly "glued" to the head (no jitter when moving).
    SetMpGamerTagVisibility(tag, 0, true)
    SetMpGamerTagVisibility(tag, 2, true)
    SetMpGamerTagAlpha(tag, 0, 255)
    SetMpGamerTagAlpha(tag, 2, 255)

    -- Blue health bar like your menu
    if SetMpGamerTagHealthBarColor then
        -- HUD colour index (18 is a light blue tone in GTA V HUD palette)
        SetMpGamerTagHealthBarColor(tag, 18)
    end
    return tag
end

local function startTagsThread()
    CreateThread(function()
        while tagsEnabled do
            local myPed = PlayerPedId()
            local myCoords = GetEntityCoords(myPed)

            -- Track which players should keep a tag this tick
            local keep = {}

            for _, ply in ipairs(GetActivePlayers()) do
                local ped = GetPlayerPed(ply)
                if ped ~= 0 and DoesEntityExist(ped) then
                    local coords = GetEntityCoords(ped)
                    local dist = #(myCoords - coords)
                    if dist < 65.0 then
                        ensureGamerTag(ply, ped)
                        keep[ply] = true
                    end
                end
            end

            -- Remove tags for players out of range / not active anymore
            for ply, _ in pairs(gamerTags) do
                if not keep[ply] then
                    removeGamerTag(ply)
                end
            end

            Wait(250)
        end

        -- Clean up when toggled off
        removeAllGamerTags()
    end)
end


-- NOTE: We intentionally do NOT draw a custom 2D health bar with DrawRect anymore.
-- That method can appear to "slide" a bit while moving due to camera projection.
-- The native MP gamer tag health bar (component 2) is perfectly anchored to the head.


local function deg2rad(d)
    return d * 0.017453292519943295
end

local function getCamDirection()
    local rot = GetGameplayCamRot(2)
    local rotX = deg2rad(rot.x)
    local rotZ = deg2rad(rot.z)
    local dirX = -math.sin(rotZ) * math.abs(math.cos(rotX))
    local dirY =  math.cos(rotZ) * math.abs(math.cos(rotX))
    local dirZ =  math.sin(rotX)
    return vector3(dirX, dirY, dirZ)
end

local function buildInstructionalScaleform()
    local sf = RequestScaleformMovie('instructional_buttons')
    while not HasScaleformMovieLoaded(sf) do
        Wait(0)
    end

    PushScaleformMovieFunction(sf, 'CLEAR_ALL')
    PopScaleformMovieFunctionVoid()

    PushScaleformMovieFunction(sf, 'SET_CLEAR_SPACE')
    PushScaleformMovieFunctionParameterInt(200)
    PopScaleformMovieFunctionVoid()

    local function addButton(slot, control, label)
        PushScaleformMovieFunction(sf, 'SET_DATA_SLOT')
        PushScaleformMovieFunctionParameterInt(slot)
        PushScaleformMovieFunctionParameterString(GetControlInstructionalButton(0, control, true))
        PushScaleformMovieFunctionParameterString(label)
        PopScaleformMovieFunctionVoid()
    end

    addButton(0, 32, 'Mover')
    addButton(1, 44, 'Subir')
    addButton(2, 38, 'Bajar')
    addButton(3, 21, 'Rapido')
    addButton(4, 36, 'Lento')
    addButton(5, 241, 'Vel +')
    addButton(6, 242, 'Vel -')

    PushScaleformMovieFunction(sf, 'DRAW_INSTRUCTIONAL_BUTTONS')
    PopScaleformMovieFunctionVoid()

    PushScaleformMovieFunction(sf, 'SET_BACKGROUND_COLOUR')
    PushScaleformMovieFunctionParameterInt(0)
    PushScaleformMovieFunctionParameterInt(0)
    PushScaleformMovieFunctionParameterInt(0)
    PushScaleformMovieFunctionParameterInt(80)
    PopScaleformMovieFunctionVoid()

    return sf
end

-- Coloca al ped en el suelo bajo la posición actual (estilo txAdmin)
local function placePedOnGround(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local c = GetEntityCoords(ped)
    local x, y, z = c.x, c.y, c.z

    RequestCollisionAtCoord(x, y, z)
    local t0 = GetGameTimer()
    while not HasCollisionLoadedAroundEntity(ped) and (GetGameTimer() - t0) < 800 do
        RequestCollisionAtCoord(x, y, z)
        Wait(0)
    end

    local groundZ = z
    local found = false

    -- 1) Native ground Z desde varios offsets
    for _, offset in ipairs({ 100.0, 50.0, 25.0, 10.0, 0.0, -10.0 }) do
        local ok, gz = GetGroundZFor_3dCoord(x, y, z + offset, false)
        if ok and gz and gz > -200.0 then
            groundZ = gz
            found = true
            break
        end
    end

    -- 2) Raycast hacia abajo si el native falla
    if not found then
        local handle = StartShapeTestRay(x, y, z + 5.0, x, y, z - 250.0, 1 + 16, ped, 7)
        local retval, hit, endCoords = GetShapeTestResult(handle)
        local guard = 0
        while retval == 1 and guard < 20 do
            Wait(0)
            retval, hit, endCoords = GetShapeTestResult(handle)
            guard = guard + 1
        end
        if hit == 1 and endCoords then
            groundZ = endCoords.z
            found = true
        end
    end

    if not found then
        groundZ = z
    end

    SetEntityCoordsNoOffset(ped, x, y, groundZ + 1.02, false, false, false)
    SetEntityVelocity(ped, 0.0, 0.0, 0.0)
    ClearPedTasksImmediately(ped)
end

local function setNoclip(state)
    local ped = PlayerPedId()
    local wasEnabled = noclipEnabled
    noclipEnabled = state and true or false

    if noclipEnabled then
        if nuiOpen then
            setNui(false)
        end

        noclipSpeed = 1.25
        if not noclipScaleform then
            noclipScaleform = buildInstructionalScaleform()
        end

        noclipPrevCamMode = GetFollowPedCamViewMode()
        -- Cámara libre (3ª persona suave); no forzamos FP como antes
        SetFollowPedCamViewMode(1)

        SetEntityVisible(ped, false, false)
        SetEntityAlpha(ped, 0, false)
        NetworkSetEntityInvisibleToNetwork(ped, true)
        SetEntityCollision(ped, false, false)
        FreezeEntityPosition(ped, true)
        SetEntityInvincible(ped, true)
        SetPlayerInvincible(PlayerId(), true)
        SetPedCanRagdoll(ped, false)
        SetEntityHasGravity(ped, false)

        QBCore.Functions.Notify(('NoClip ON · Vel %.1fx · Shift rápido · rueda = velocidad'):format(noclipSpeed), 'success')

        CreateThread(function()
            while noclipEnabled do
                ped = PlayerPedId()
                DisableAllControlActions(0)
                EnableControlAction(0, 1, true)   -- look
                EnableControlAction(0, 2, true)
                EnableControlAction(0, 245, true) -- chat
                EnableControlAction(0, 249, true) -- push to talk

                -- Velocidad con rueda del ratón
                if IsDisabledControlJustPressed(0, 241) or IsDisabledControlJustPressed(0, 15) then
                    noclipSpeed = math.min(12.0, noclipSpeed + 0.35)
                    QBCore.Functions.Notify(('Velocidad NoClip: %.1fx'):format(noclipSpeed), 'primary')
                elseif IsDisabledControlJustPressed(0, 242) or IsDisabledControlJustPressed(0, 14) then
                    noclipSpeed = math.max(0.2, noclipSpeed - 0.35)
                    QBCore.Functions.Notify(('Velocidad NoClip: %.1fx'):format(noclipSpeed), 'primary')
                end

                local speed = noclipSpeed
                if IsDisabledControlPressed(0, 21) then -- Shift
                    speed = speed * 4.0
                elseif IsDisabledControlPressed(0, 36) then -- Ctrl
                    speed = speed * 0.25
                end

                -- Frame-independent (estilo freecam txAdmin)
                local dt = GetFrameTime()
                local step = speed * 60.0 * dt
                local pos = GetEntityCoords(ped)
                local dir = getCamDirection()
                local right = vector3(-dir.y, dir.x, 0.0)
                local len = math.sqrt(right.x * right.x + right.y * right.y)
                if len > 0.001 then
                    right = vector3(right.x / len, right.y / len, 0.0)
                end

                if IsDisabledControlPressed(0, 32) then pos = pos + dir * step end -- W
                if IsDisabledControlPressed(0, 33) then pos = pos - dir * step end -- S
                if IsDisabledControlPressed(0, 34) then pos = pos - right * step end -- A
                if IsDisabledControlPressed(0, 35) then pos = pos + right * step end -- D
                if IsDisabledControlPressed(0, 44) or IsDisabledControlPressed(0, 22) then -- Q / Space subir
                    pos = vector3(pos.x, pos.y, pos.z + step)
                end
                if IsDisabledControlPressed(0, 38) then -- E bajar
                    pos = vector3(pos.x, pos.y, pos.z - step)
                end

                SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z, false, false, false)
                SetEntityVelocity(ped, 0.0, 0.0, 0.0)
                local camRot = GetGameplayCamRot(2)
                SetEntityHeading(ped, camRot.z)

                if noclipScaleform then
                    DrawScaleformMovieFullscreen(noclipScaleform, 255, 255, 255, 255, 0)
                end

                Wait(0)
            end
        end)
    else
        if wasEnabled then
            if noclipScaleform then
                SetScaleformMovieAsNoLongerNeeded(noclipScaleform)
                noclipScaleform = nil
            end

            -- Restaurar y aterrizar en el suelo
            SetEntityHasGravity(ped, true)
            SetEntityCollision(ped, true, true)
            FreezeEntityPosition(ped, false)
            SetEntityInvincible(ped, false)
            SetPlayerInvincible(PlayerId(), false)
            SetPedCanRagdoll(ped, true)
            NetworkSetEntityInvisibleToNetwork(ped, false)
            ResetEntityAlpha(ped)
            SetEntityVisible(ped, true, false)

            placePedOnGround(ped)

            if noclipPrevCamMode ~= nil then
                SetFollowPedCamViewMode(noclipPrevCamMode)
                noclipPrevCamMode = nil
            end

            QBCore.Functions.Notify('NoClip OFF · aterrizado en el suelo', 'primary')
        end
    end
end



local function setInvisibility(state)
    local ped = PlayerPedId()
    invisibilityEnabled = state and true or false

    if invisibilityEnabled then
        NetworkSetEntityInvisibleToNetwork(ped, true)
        SetEntityVisible(ped, false, false)
        SetEntityAlpha(ped, 0, false)
        QBCore.Functions.Notify('Invisibility enabled', 'success')
    else
        NetworkSetEntityInvisibleToNetwork(ped, false)
        ResetEntityAlpha(ped)
        SetEntityVisible(ped, true, false)
        QBCore.Functions.Notify('Invisibility disabled', 'error')
    end
end

local function normalizeBindKey(key)
    key = tostring(key or ''):upper():gsub('^%s+', ''):gsub('%s+$', '')
    if key == '' then return nil end
    if key == ' ' or key == 'SPACEBAR' then key = 'SPACE' end
    return key
end

local function loadQuickBinds()
    local savedNoclip = GetResourceKvpString('zyra_quickbind_noclip')
    local savedInvisibility = GetResourceKvpString('zyra_quickbind_invisibility')
    local savedDeleteCar = GetResourceKvpString('zyra_quickbind_deletecar')

    quickBinds.noclip = normalizeBindKey(savedNoclip) or quickBinds.noclip
    quickBinds.invisibility = normalizeBindKey(savedInvisibility) or quickBinds.invisibility
    quickBinds.deletecar = normalizeBindKey(savedDeleteCar) or quickBinds.deletecar
end

local function bindKeyboardKey(key, commandName)
    key = normalizeBindKey(key)
    if not key then return end
    ExecuteCommand(('bind keyboard %s "%s"'):format(key, commandName))
end

local function unbindKeyboardKey(key)
    key = normalizeBindKey(key)
    if not key then return end
    ExecuteCommand(('unbind keyboard %s'):format(key))
end

local function applyQuickBinds()
    bindKeyboardKey(quickBinds.noclip, 'zyra_qa_noclip')
    bindKeyboardKey(quickBinds.invisibility, 'zyra_qa_invisibility')
    bindKeyboardKey(quickBinds.deletecar, 'zyra_qa_deletecar')
end

local function getVehicleTuningData(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    SetVehicleModKit(veh, 0)

    local function getModInfo(modType)
        local count = GetNumVehicleMods(veh, modType)
        local current = GetVehicleMod(veh, modType)
        return { count = count, current = current }
    end

    local extras = {}
    for i = 1, 12 do
        if DoesExtraExist(veh, i) then
            extras[tostring(i)] = IsVehicleExtraTurnedOn(veh, i)
        end
    end

    local primary, secondary = GetVehicleColours(veh)

    return {
        motor = getModInfo(11),
        frenos = getModInfo(12),
        suspension = getModInfo(15),
        armadura = getModInfo(16),
        transmision = getModInfo(13),
        turbo = IsToggleModOn(veh, 18),
        spoiler = getModInfo(0),
        bumperF = getModInfo(1),
        hood = getModInfo(7),
        windowTint = GetVehicleWindowTint(veh),
        primaryColor = primary,
        secondaryColor = secondary,
        extras = extras
    }
end

local function openQuickMenu()
    if quickMenuOpen then
        closeQuickMenu()
        return
    end

    if nuiOpen then
        setNui(false)
        SendNUIMessage({ action = "setVisible", visible = false })
    end

    QBCore.Functions.TriggerCallback('zyra_adminpanel:server:canUseQuickAccess', function(ok)
        if not ok then
            QBCore.Functions.Notify(Locale('quick_no_access'), 'error')
            return
        end

        quickMenuOpen = true
        SetNuiFocus(true, true)
        SetNuiFocusKeepInput(false)
        local localeCode, translations = NuiLocale()
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh == 0 then veh = GetVehiclePedIsUsing(ped) end
        local inVeh = (veh ~= 0 and DoesEntityExist(veh))
        local tuningData = inVeh and getVehicleTuningData(veh) or nil
        SendNUIMessage({
            action = 'openQuickMenu',
            binds = quickBinds,
            inVeh = inVeh,
            tuning = tuningData,
            toggles = {
                noclip = noclipEnabled,
                invisibility = invisibilityEnabled,
                tags = tagsEnabled,
                godmode = godmodeEnabled or false,
                nightvision = nightvisionEnabled or false,
                thermalvision = thermalvisionEnabled or false,
                superjump = superjumpEnabled or false,
                infammo = infammoEnabled or false,
                showcoords = showcoordsEnabled or false,
                streamermode = streamerModeEnabled or false,
                infstamina = infstaminaEnabled or false,
                nofalldamage = nofalldamageEnabled or false,
                enginealwayson = enginealwaysonEnabled or false,
                headlight = headlightEnabled or false,
                inspector = inspectorEnabled or false,
                skeletonplayers = skeletonPlayersEnabled or false,
                skeletonnpcs = skeletonNpcsEnabled or false,
                aimbot = aimbotEnabled or false,
                flyingpunch = flyingPunchEnabled or false,
                yeetcars = yeetCarsEnabled or false
            },
            locale = localeCode,
            translations = translations
        })
    end)
end

local function closeQuickMenu()
    quickMenuOpen = false
    if not nuiOpen then
        SetNuiFocus(false, false)
    end
    SetNuiFocusKeepInput(false)
    SendNUIMessage({ action = 'closeQuickMenu' })
end

setNui = function(open, stage)
    if open and quickMenuOpen then
        closeQuickMenu()
    end
    SetNuiFocus(open, open)
    SetNuiFocusKeepInput(false)
    nuiOpen = open
    local localeCode, translations = NuiLocale()
    SendNUIMessage({
        action = "setVisible",
        visible = open,
        stage = stage or "login",
        locale = localeCode,
        translations = translations
    })
end


-- Spectate state (compatible with long distances / OneSync)
local spectateActive = false
local spectatePending = false
local spectateTargetId = nil
local spectateReturn = { coords = nil, heading = nil, visible = true, invincible = false }
local spectatePrevCamMode = nil

local function restoreFromSpectate()
    local ped = PlayerPedId()
    local pid = PlayerId()
    local rCoords = spectateReturn.coords

    ClearFocus()
    FreezeEntityPosition(ped, true)
    NetworkSetEntityInvisibleToNetwork(ped, false)
    ResetEntityAlpha(ped)
    SetEntityVisible(ped, spectateReturn.visible ~= false, false)
    SetEntityInvincible(ped, spectateReturn.invincible == true)
    SetPlayerInvincible(pid, spectateReturn.invincible == true)
    SetEntityCollision(ped, true, true)

    if rCoords then
        RequestCollisionAtCoord(rCoords.x, rCoords.y, rCoords.z)
        SetFocusArea(rCoords.x, rCoords.y, rCoords.z, 0.0, 0.0, 0.0)
        SetEntityCoordsNoOffset(ped, rCoords.x, rCoords.y, rCoords.z, false, false, false)
        local timeout = GetGameTimer() + 5000
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < timeout do Wait(0) end
        SetEntityCoordsNoOffset(ped, rCoords.x, rCoords.y, rCoords.z, false, false, false)
        SetEntityHeading(ped, spectateReturn.heading or 0.0)
    end

    if spectatePrevCamMode ~= nil then
        SetFollowPedCamViewMode(spectatePrevCamMode)
        spectatePrevCamMode = nil
    end

    SetFocusEntity(ped)
    SetPlayerControl(pid, true, 0)
    FreezeEntityPosition(ped, false)
end

local function stopSpectate(silent)
    if not spectateActive and not spectatePending then return end

    local ped = PlayerPedId()
    local targetPlayer = spectateTargetId and GetPlayerFromServerId(spectateTargetId) or -1
    local targetPed = (targetPlayer ~= -1) and GetPlayerPed(targetPlayer) or ped
    NetworkSetInSpectatorMode(false, targetPed)

    spectateActive = false
    spectatePending = false
    spectateTargetId = nil
    restoreFromSpectate()
    if not silent then QBCore.Functions.Notify("Has salido del modo spectate", "primary") end
end

local function activateSpectate(serverId)
    local player = GetPlayerFromServerId(serverId)
    if player == -1 then return false end
    local targetPed = GetPlayerPed(player)
    if targetPed == 0 or not DoesEntityExist(targetPed) then return false end

    local tcoords = GetEntityCoords(targetPed)
    RequestCollisionAtCoord(tcoords.x, tcoords.y, tcoords.z)
    SetFocusArea(tcoords.x, tcoords.y, tcoords.z, 0.0, 0.0, 0.0)
    NetworkSetInSpectatorMode(true, targetPed)
    SetFocusEntity(targetPed)

    spectatePending = false
    spectateActive = true
    QBCore.Functions.Notify(("Specteando a #%s (ESC para salir)"):format(serverId), "success")

    CreateThread(function()
        while spectateActive do
            Wait(0)
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 23, true)
            DisableControlAction(0, 75, true)
            DisableControlAction(0, 37, true)
            DisableControlAction(0, 322, true)
            DisableControlAction(0, 200, true)
            DisableControlAction(0, 199, true)
            if IsDisabledControlJustPressed(0, 322) or IsDisabledControlJustPressed(0, 200) then
                stopSpectate(false)
                break
            end
            local pl = GetPlayerFromServerId(spectateTargetId or -1)
            if pl == -1 then
                stopSpectate(true)
                QBCore.Functions.Notify("El jugador dejó de estar disponible.", "error")
                break
            end
        end
    end)
    return true
end

local function startSpectate(serverId)
    serverId = tonumber(serverId)
    if not serverId then return end

    if spectateActive or spectatePending then
        stopSpectate(true)
        Wait(150)
    end

    local ped = PlayerPedId()
    local pid = PlayerId()
    spectateReturn.coords = GetEntityCoords(ped)
    spectateReturn.heading = GetEntityHeading(ped)
    spectateReturn.visible = IsEntityVisible(ped)
    spectateReturn.invincible = GetPlayerInvincible(pid)
    spectatePrevCamMode = GetFollowPedCamViewMode()
    spectateTargetId = serverId
    spectatePending = true

    if nuiOpen then setNui(false) end
    FreezeEntityPosition(ped, true)
    SetEntityVisible(ped, false, false)
    SetEntityInvincible(ped, true)
    SetPlayerInvincible(pid, true)
    SetEntityCollision(ped, false, false)
    NetworkSetEntityInvisibleToNetwork(ped, true)

    if activateSpectate(serverId) then return end

    -- The target is outside the client's streaming scope. Ask the server for
    -- authoritative OneSync coordinates, move close while invisible, then attach.
    TriggerServerEvent('zyra_adminpanel:server:prepareSpectate', serverId)
end

RegisterNetEvent('zyra_adminpanel:client:prepareSpectate', function(serverId, coords)
    if not spectatePending or tonumber(serverId) ~= tonumber(spectateTargetId) then return end
    if type(coords) ~= 'table' or not coords.x or not coords.y or not coords.z then
        stopSpectate(true)
        QBCore.Functions.Notify('No se pudieron obtener las coordenadas del jugador.', 'error')
        return
    end

    local ped = PlayerPedId()
    RequestCollisionAtCoord(coords.x, coords.y, coords.z)
    SetFocusArea(coords.x, coords.y, coords.z, 0.0, 0.0, 0.0)
    SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z + 8.0, false, false, false)

    CreateThread(function()
        local timeout = GetGameTimer() + 10000
        while spectatePending and GetGameTimer() < timeout do
            if activateSpectate(tonumber(serverId)) then return end
            Wait(100)
        end
        if spectatePending then
            stopSpectate(true)
            QBCore.Functions.Notify('No se pudo cargar al jugador para spectate.', 'error')
        end
    end)
end)


RegisterNUICallback("close", function(_, cb)
    setNui(false)
    cb(true)
end)

-- 🦆 Despedida Zyra: overlay + sonido "Zyra" antes de la desconexión
RegisterNetEvent('zyra_adminmenu:client:zyraFarewell', function()
    SendNUIMessage({ action = 'zyraFarewell' })
end)

-- Toggle noclip from the panel
RegisterNUICallback('toggleNoclip', function(_, cb)
    setNoclip(not noclipEnabled)
    cb(true)
end)

-- Toggle tags from the panel
RegisterNUICallback('toggleTags', function(_, cb)
    tagsEnabled = not tagsEnabled
    if tagsEnabled then
        startTagsThread()
        QBCore.Functions.Notify('Tags enabled', 'success')
    else
        QBCore.Functions.Notify('Tags disabled', 'error')
    end
    cb(true)
end)

-- =========================
-- Vehicle actions (Delete / Fix)
-- =========================

local function requestEntityControl(entity, timeoutMs)
    if not entity or entity == 0 then return false end
    timeoutMs = timeoutMs or 1500
    if NetworkHasControlOfEntity(entity) then return true end

    NetworkRequestControlOfEntity(entity)
    local start = GetGameTimer()
    while not NetworkHasControlOfEntity(entity) and (GetGameTimer() - start) < timeoutMs do
        Wait(0)
        NetworkRequestControlOfEntity(entity)
    end
    return NetworkHasControlOfEntity(entity)
end

local function deleteVehicleEntity(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    if netId and netId ~= 0 then
        TriggerServerEvent('zyra_adminpanel:server:deleteNetEntity', netId)
    end

    if requestEntityControl(veh, 2000) then
        SetEntityAsMissionEntity(veh, true, true)
        DeleteVehicle(veh)
        if DoesEntityExist(veh) then
            DeleteEntity(veh)
        end
    end
    return not DoesEntityExist(veh)
end

local function fixVehicleEntity(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    if not requestEntityControl(veh, 2000) then return false end

    SetVehicleEngineHealth(veh, 1000.0)
    SetVehicleBodyHealth(veh, 1000.0)
    SetVehiclePetrolTankHealth(veh, 1000.0)
    SetVehicleFixed(veh)
    SetVehicleDeformationFixed(veh)
    SetVehicleUndriveable(veh, false)
    SetVehicleDirtLevel(veh, 0.0)
    if SetVehicleFuelLevel then
        SetVehicleFuelLevel(veh, 100.0)
    end
    SetVehicleEngineOn(veh, true, true, false)

    -- Fix tyres & windows
    for i = 0, 7 do
        SetVehicleTyreFixed(veh, i)
    end
    for w = 0, 7 do
        FixVehicleWindow(veh, w)
    end
    return true
end

-- Delete the closest vehicle to the player (within a sensible radius)
RegisterNUICallback('deleteNearestVehicle', function(_, cb)
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local veh = GetClosestVehicle(coords.x, coords.y, coords.z, 12.0, 0, 71)

    if veh == 0 or not DoesEntityExist(veh) then
        QBCore.Functions.Notify('No hay ningún vehículo cerca.', 'error')
        cb(true)
        return
    end

    -- If player is inside, prefer that one
    local inVeh = GetVehiclePedIsIn(ped, false)
    if inVeh ~= 0 and DoesEntityExist(inVeh) then
        veh = inVeh
    end

    if deleteVehicleEntity(veh) then
        QBCore.Functions.Notify(Locale('vehicle_deleted'), 'success')
    else
        QBCore.Functions.Notify(Locale('vehicle_delete_failed'), 'error')
    end
    cb(true)
end)

-- Fix the current vehicle (only if player is inside)
RegisterNUICallback('fixCurrentVehicle', function(_, cb)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or not DoesEntityExist(veh) then
        QBCore.Functions.Notify(Locale('vehicle_need_inside'), 'error')
        cb(true)
        return
    end

    if fixVehicleEntity(veh) then
        QBCore.Functions.Notify(Locale('vehicle_fixed'), 'success')
    else
        QBCore.Functions.Notify(Locale('vehicle_fix_failed'), 'error')
    end
    cb(true)
end)

RegisterNUICallback("login", function(data, cb)
    -- Send to server for validation (whitelist + optional local login)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:tryLogin", function(ok, msg)
        if ok then
            SendNUIMessage({ action = "toast", kind = "success", message = msg or Locale('access_granted') })
            SendNUIMessage({ action = "setStage", stage = "panel" })
        else
            SendNUIMessage({ action = "toast", kind = "error", message = msg or Locale('access_denied') })
        end
        cb(true)
    end, data)
end)

RegisterNUICallback("panelAction", function(data, cb)
    if not data then cb(true) return end

    if data.action == "close" then
        setNui(false)
        cb(true)
        return
    end

    -- Kick confirm from NUI modal
    if data.action == "kickConfirm" and data.id and data.reason then
        local id = tonumber(data.id)
        local reason = tostring(data.reason or "Kicked")
        if id then
            TriggerServerEvent("zyra_adminpanel:server:kickPlayer", id, reason)
        end
        cb(true)
        return
    end

    
    -- CK confirm from NUI modal (delete selected character)
    if data.action == "ckConfirm" and data.id and data.citizenid then
        local raw = data.id
        local citizenid = tostring(data.citizenid)
        if citizenid ~= "" then
            TriggerServerEvent("zyra_adminpanel:server:ckDeleteCharacter", raw, citizenid)
        end
        cb(true)
        return
    end

    -- Vehicle delete confirm from NUI modal
    if data.action == "vehicleDelConfirm" and data.id and data.plate then
        local raw = data.id
        local plate = tostring(data.plate or "")
        if plate ~= "" then
            TriggerServerEvent("zyra_adminpanel:server:deleteVehicle", raw, plate)
        end
        cb(true)
        return
    end

-- Spawn vehicle (local admin)
    if data.action == "spawnVehConfirm" and data.model then
        local model = tostring(data.model)

        CreateThread(function()
            local ped = PlayerPedId()
            if not ped or ped == 0 then return end

            local hash = joaat(model)
            if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
                QBCore.Functions.Notify("Modelo inválido: " .. model, "error")
                return
            end

            RequestModel(hash)
            local timeout = GetGameTimer() + 8000
            while not HasModelLoaded(hash) do
                Wait(10)
                if GetGameTimer() > timeout then
                    QBCore.Functions.Notify("No se pudo cargar el modelo: " .. model, "error")
                    return
                end
            end

            local coords = GetEntityCoords(ped)
            local heading = GetEntityHeading(ped)
            local forward = GetEntityForwardVector(ped)
            local spawnCoords = vector3(coords.x + forward.x * 3.0, coords.y + forward.y * 3.0, coords.z + 0.5)

            local veh = CreateVehicle(hash, spawnCoords.x, spawnCoords.y, spawnCoords.z, heading, true, false)
            if veh and veh ~= 0 then
                SetEntityAsMissionEntity(veh, true, true)
                SetVehicleOnGroundProperly(veh)
                SetPedIntoVehicle(ped, veh, -1)
                SetModelAsNoLongerNeeded(hash)
                QBCore.Functions.Notify("Vehículo spawneado: " .. model, "success")
            else
                QBCore.Functions.Notify("No se pudo spawnear el vehículo.", "error")
            end
        end)

        cb(true)
        return
    end

    -- Clear inventory confirm from NUI modal
    if data.action == "clearInvConfirm" and data.id then
        local id = tonumber(data.id)
        if id then
            TriggerServerEvent("zyra_adminpanel:server:clearInventory", id)
        end
        cb(true)
        return
    end

    -- Give items confirm from NUI modal
    if data.action == "giveItemsConfirm" and data.id and type(data.items) == 'table' then
        local id = tonumber(data.id)
        if id then
            local items = {}
            for _, it in ipairs(data.items) do
                local name = tostring(it.name or '')
                local amount = tonumber(it.amount or 0) or 0
                amount = math.floor(amount)
                if name ~= '' and amount > 0 then
                    table.insert(items, { name = name, amount = amount })
                end
            end
            if #items > 0 then
                TriggerServerEvent('zyra_adminpanel:server:giveItems', id, items)
            else
                QBCore.Functions.Notify('No se seleccionaron ítems válidos.', 'error')
            end
        end
        cb(true)
        return
    end

    -- Give vehicles confirm from NUI modal
    if data.action == "giveVehiclesConfirm" and data.id and type(data.vehicles) == 'table' then
        local id = tonumber(data.id)
        if id then
            local vehicles = {}
            for _, v in ipairs(data.vehicles) do
                local model = tostring(v.model or '')
                if model ~= '' then
                    table.insert(vehicles, model)
                end
            end
            if #vehicles > 0 then
                TriggerServerEvent('zyra_adminpanel:server:giveVehicles', id, vehicles)
            else
                QBCore.Functions.Notify('No se seleccionaron vehículos válidos.', 'error')
            end
        end
        cb(true)
        return
    end

    
    -- Assign job confirm from NUI modal
    if data.action == "assignJobConfirm" and data.id and data.job and data.grade ~= nil then
        local id = tonumber(data.id)
        local job = tostring(data.job or '')
        local grade = tonumber(data.grade) or 0
        grade = math.floor(grade)
        if id and job ~= '' then
            TriggerServerEvent("zyra_adminpanel:server:assignJob", id, job, grade)
        end
        cb(true)
        return
    end

    -- Manage money confirm from NUI modal
    if data.action == "manageMoneyConfirm" and data.id and data.amount and data.type then
        local id = tonumber(data.id)
        local amount = tonumber(data.amount) or 0
        amount = math.floor(amount)
        local typ = tostring(data.type or 'bank')
        if id and amount > 0 then
            TriggerServerEvent('zyra_adminpanel:server:manageMoney', id, amount, typ)
        end
        cb(true)
        return
    end

    -- Change skin confirm from NUI modal
    if data.action == "skinConfirm" and data.id then
        local id = tonumber(data.id)
        if id then
            TriggerServerEvent('zyra_adminpanel:server:openClothingMenu', id)
        end
        cb(true)
        return
    end

-- Kill confirm from NUI modal
    if data.action == "killConfirm" and data.id then
        local id = tonumber(data.id)
        if id then
            TriggerServerEvent("zyra_adminpanel:server:killPlayer", id)
        end
        cb(true)
        return
    end

    -- Revive confirm from NUI modal
    if data.action == "reviveConfirm" and data.id then
        local id = tonumber(data.id)
        if id then
            TriggerServerEvent("zyra_adminpanel:server:revivePlayer", id)
        end
        cb(true)
        return
    end

    -- Teleport confirm from NUI modal (admin -> target, works at any distance via OneSync)
    if data.action == "tpConfirm" and data.id then
        local id = tonumber(data.id)
        if id then TriggerServerEvent("zyra_adminpanel:server:gotoPlayer", id) end
        cb(true)
        return
    end

    -- Bring here confirm from NUI modal (teleport target -> admin)
    if data.action == "bringConfirm" and data.id then
        local id = tonumber(data.id)
        if id then
            local ped = PlayerPedId()
            local coords = GetEntityCoords(ped)
            local heading = GetEntityHeading(ped)
            TriggerServerEvent("zyra_adminpanel:server:bringPlayer", id, { x = coords.x, y = coords.y, z = coords.z, h = heading })
            QBCore.Functions.Notify("Solicitud de bring enviada.", "success")
        end
        cb(true)
        return
    end


-- Freeze confirm from NUI modal (toggle)
if data.action == "freezeConfirm" and data.id then
    local id = tonumber(data.id)
    if id then
        TriggerServerEvent("zyra_adminpanel:server:toggleFreeze", id)
    end
    cb(true)
    return
end



    -- Zyra Tracker: targeted warning from live map
    if data.action == "trackerWarn" and data.id then
        local id = tonumber(data.id)
        local title = tostring(data.title or "Aviso administrativo")
        local text = tostring(data.text or "")
        if id and text ~= "" then
            TriggerServerEvent("zyra_adminpanel:server:trackerWarn", id, title, text)
        end
        cb(true)
        return
    end

    if data.action == 'resourceAction' and data.resource and data.kind then
        local kind = tostring(data.kind)
        TriggerServerEvent('zyra_adminpanel:server:resourceAction', kind, tostring(data.resource))
        local actionLabel = 'Acción enviada a '
        if kind == 'restart' then
            actionLabel = 'Restart enviado a '
        elseif kind == 'stop' then
            actionLabel = 'Stop enviado a '
        elseif kind == 'start' then
            actionLabel = 'Start enviado a '
        elseif kind == 'ensure' then
            actionLabel = 'Ensure enviado a '
        end
        cb({ ok = true, message = actionLabel .. tostring(data.resource) })
        return
    end

    if data.action == 'executeConsoleCommand' and data.command then
        local cmd = tostring(data.command or '')
        cmd = cmd:gsub('^%s+', ''):gsub('%s+$', '')

        if cmd == '' then
            cb({ ok = false, message = 'Escribe un comando' })
            return
        end

        if cmd:sub(1, 1) == '/' then
            cmd = cmd:sub(2)
        end

        local lower = cmd:lower()
        local isServerResCmd = lower:match('^ensure%s+') or lower:match('^stop%s+') or lower:match('^start%s+') or lower:match('^restart%s+')
        if isServerResCmd then
            TriggerServerEvent('zyra_adminpanel:server:runServerCommand', cmd)
            cb({ ok = true, message = 'Comando de servidor: ' .. cmd })
            return
        end

        ExecuteCommand(cmd)
        TriggerServerEvent('zyra_adminpanel:server:logConsoleCommand', cmd)
        cb({ ok = true, message = 'Comando ejecutado en F8: ' .. cmd })
        return
    end

    -- Player detail function buttons (Players -> ⚙️)
    if data.action == "playerFn" and data.fn and data.id then
        local fn = tostring(data.fn)
        local id = tonumber(data.id)

        if fn == "spectate" then
            startSpectate(id)
        elseif fn == "clearinv" then
            -- In case the UI calls this directly without the modal
            TriggerServerEvent("zyra_adminpanel:server:clearInventory", id)
        elseif fn == "kill" then
            -- In case the UI calls this directly without the modal
            TriggerServerEvent("zyra_adminpanel:server:killPlayer", id)
        elseif fn == "revive" then
            -- In case the UI calls this directly without the modal
            TriggerServerEvent("zyra_adminpanel:server:revivePlayer", id)
        elseif fn == "freeze" then
            TriggerServerEvent("zyra_adminpanel:server:toggleFreeze", id)
        elseif fn == "tp" then
            TriggerServerEvent("zyra_adminpanel:server:gotoPlayer", id)
        else
            QBCore.Functions.Notify(("Función no implementada: %s"):format(fn), "error")
        end

        cb(true)
        return
    end

    cb(true)
end)


-- Generic safe teleport used by Bring and Teleport to player.
RegisterNetEvent('zyra_adminpanel:client:teleportToCoords', function(coords, message)
    if type(coords) ~= 'table' then return end
    local x, y, z = tonumber(coords.x), tonumber(coords.y), tonumber(coords.z)
    if not x or not y or not z then return end

    local ped = PlayerPedId()
    DoScreenFadeOut(250)
    while not IsScreenFadedOut() do Wait(0) end
    RequestCollisionAtCoord(x, y, z)
    SetFocusArea(x, y, z, 0.0, 0.0, 0.0)
    SetEntityCoordsNoOffset(ped, x, y, z + 0.5, false, false, false)
    SetEntityHeading(ped, tonumber(coords.h) or GetEntityHeading(ped))
    local timeout = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < timeout do Wait(10) end
    ClearFocus()
    DoScreenFadeIn(250)
    QBCore.Functions.Notify(message or 'Teleport realizado.', 'success')
end)


-- Open clothing menu on the target client (triggered by server)
RegisterNetEvent('zyra_adminpanel:client:openClothingMenu', function(menu)
    local m = tostring(menu or 'qb-clothing')

    if m == 'illenium-appearance' then
        -- illenium-appearance customization
        if GetResourceState('illenium-appearance') ~= 'started' then
            QBCore.Functions.Notify('illenium-appearance no está iniciado.', 'error')
            return
        end

        -- Open the appearance customization menu and save when finished
        local ok, err = pcall(function()
            exports['illenium-appearance']:startPlayerCustomization(function(appearance)
                if appearance then
                    TriggerServerEvent('illenium-appearance:server:saveAppearance', appearance)
                end
            end, {
                components = true,
                props = true,
            })
        end)

        if not ok then
            print('[zyra_adminpanel] illenium-appearance error:', err)
            QBCore.Functions.Notify('No se pudo abrir illenium-appearance.', 'error')
        end
        return
    end

    -- Default qb-clothing
    if GetResourceState('qb-clothing') ~= 'started' then
        QBCore.Functions.Notify('qb-clothing no está iniciado.', 'error')
        return
    end

    TriggerEvent('qb-clothing:client:openMenu')
end)


-- Kill event (triggered by server)
RegisterNetEvent('zyra_adminpanel:client:killMe', function()
    local ped = PlayerPedId()
    if ped and ped ~= 0 and DoesEntityExist(ped) then
        SetEntityHealth(ped, 0)
    end
end)


-- Revive event (triggered by server)
RegisterNetEvent('zyra_adminpanel:client:reviveMe', function()
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end

    -- Try common QBCore ambulance/hospital events (different servers use different names)
    pcall(function() TriggerEvent('hospital:client:Revive') end)
    pcall(function() TriggerEvent('qb-ambulancejob:client:Revive') end)

    -- Fallback: basic revive
    local coords = GetEntityCoords(ped)
    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, GetEntityHeading(ped), true, false)
    ClearPedBloodDamage(ped)
    ClearPedTasksImmediately(ped)
    SetEntityHealth(ped, 200)

-- Freeze toggle event (triggered by server)
local __adminFreeze = false

local function __setFrozenState(state)
    __adminFreeze = state and true or false

    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end

    ClearPedTasksImmediately(ped)
    SetEntityVelocity(ped, 0.0, 0.0, 0.0)
    FreezeEntityPosition(ped, __adminFreeze)

    if IsPedInAnyVehicle(ped, false) then
        local veh = GetVehiclePedIsIn(ped, false)
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            SetEntityVelocity(veh, 0.0, 0.0, 0.0)
            FreezeEntityPosition(veh, __adminFreeze)
        end
    end

    if __adminFreeze then
        TaskStandStill(ped, -1)
    else
        ClearPedTasksImmediately(ped)
    end
end

CreateThread(function()
    while true do
        if __adminFreeze then
            local ped = PlayerPedId()
            if ped and ped ~= 0 and DoesEntityExist(ped) then
                FreezeEntityPosition(ped, true)
                SetEntityVelocity(ped, 0.0, 0.0, 0.0)

                if IsPedInAnyVehicle(ped, false) then
                    local veh = GetVehiclePedIsIn(ped, false)
                    if veh and veh ~= 0 and DoesEntityExist(veh) then
                        FreezeEntityPosition(veh, true)
                        SetEntityVelocity(veh, 0.0, 0.0, 0.0)
                    end
                end
            end

            DisableAllControlActions(0)
            DisableControlAction(0, 30, true) -- move left/right
            DisableControlAction(0, 31, true) -- move forward/back
            DisableControlAction(0, 32, true) -- W
            DisableControlAction(0, 33, true) -- S
            DisableControlAction(0, 34, true) -- A
            DisableControlAction(0, 35, true) -- D
            DisableControlAction(0, 21, true) -- sprint
            DisableControlAction(0, 22, true) -- jump
            DisableControlAction(0, 23, true) -- enter/exit vehicle
            DisableControlAction(0, 24, true) -- attack
            DisableControlAction(0, 25, true) -- aim
            DisableControlAction(0, 44, true) -- cover

            EnableControlAction(0, 1, true)   -- look left/right
            EnableControlAction(0, 2, true)   -- look up/down
            EnableControlAction(0, 200, true) -- pause menu
            EnableControlAction(0, 245, true) -- chat
            EnableControlAction(0, 322, true) -- ESC
            Wait(0)
        else
            Wait(1000)
        end
    end
end)

RegisterNetEvent('zyra_adminpanel:client:setFreeze', function(state)
    __setFrozenState(state)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if __adminFreeze then
        local ped = PlayerPedId()
        if ped and ped ~= 0 and DoesEntityExist(ped) then
            FreezeEntityPosition(ped, false)
            if IsPedInAnyVehicle(ped, false) then
                local veh = GetVehiclePedIsIn(ped, false)
                if veh and veh ~= 0 and DoesEntityExist(veh) then
                    FreezeEntityPosition(veh, false)
                end
            end
        end
    end
end)

end)


-- Players list for NUI
RegisterNUICallback("getPlayers", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:getPlayers", function(data)
        cb(data or { players = {} })
    end)
end)

-- Player details for the Players -> Settings page
RegisterNUICallback("getPlayerDetails", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:getPlayerDetails", function(payload)
        cb(payload or { ok = false })
    end, data)
end)

-- Get all characters for a player (for CK modal)
RegisterNUICallback("getPlayerCharacters", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:getPlayerCharacters", function(payload)
        cb(payload or { ok = false })
    end, data)
end)


RegisterNUICallback("getSettingsData", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:getSettingsData", function(payload)
        cb(payload or { ok = false })
    end)
end)

RegisterNUICallback("changeOwnPassword", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:updateOwnPassword", function(ok, msg)
        cb({ ok = ok, message = msg })
    end, data)
end)

RegisterNUICallback("getDashboard", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:getDashboard", function(payload)
        cb(payload or {})
    end)
end)

RegisterNUICallback('getConsoleData', function(_, cb)
    QBCore.Functions.TriggerCallback('zyra_adminpanel:server:getConsoleData', function(payload)
        cb(payload or { ok = false, logs = {}, resources = {}, metrics = {} })
    end)
end)

RegisterNUICallback('downloadConsoleLog', function(_, cb)
    QBCore.Functions.TriggerCallback('zyra_adminpanel:server:downloadConsoleLog', function(payload)
        cb(payload or { ok = false, message = 'No se pudo guardar el log' })
    end)
end)

RegisterNUICallback("saveStaffCreds", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:updateAccount", function(ok, msg)
        cb({ ok = ok, message = msg })
    end, data)
end)

-- Send announcement to everyone
RegisterNUICallback("sendAnnouncement", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:sendAnnouncement", function(ok, msg)
        cb({ ok = ok, message = msg })
    end, data)
end)

-- Send QBCore shared items list to NUI (for Give Items modal)
RegisterNUICallback('getQbItems', function(_, cb)
    local out = {}
    local shared = QBCore and QBCore.Shared and QBCore.Shared.Items or {}

    for name, item in pairs(shared) do
        if name and item then
            table.insert(out, {
                name = name,
                label = item.label or name,
                image = item.image
            })
        end
    end

    table.sort(out, function(a, b)
        return tostring(a.label or a.name) < tostring(b.label or b.name)
    end)

    cb({ items = out })
end)

-- Send QBCore shared vehicles list to NUI (for Add Vehicle modal)
RegisterNUICallback('getQbVehicles', function(_, cb)
    local ok, result = pcall(function()
        local out = {}
        local shared = {}

        if QBCore and QBCore.Shared then
            local s = QBCore.Shared.Vehicles
            if type(s) == 'table' then shared = s end
        end

        -- Fallbacks: direct export / bridge catalog
        if next(shared) == nil then
            local ok2, s2 = pcall(function()
                if GetResourceState('qb-core') == 'started' then
                    local core = exports['qb-core']:GetCoreObject()
                    return core and core.Shared and core.Shared.Vehicles or {}
                end
                if GetResourceState('qbx_core') == 'started' then
                    return exports.qbx_core:GetVehiclesByName() or {}
                end
                return Config.VehicleCatalog or {}
            end)
            if ok2 and type(s2) == 'table' then shared = s2 end
        end

        local count = 0
        local MAX = 3000
        for key, v in pairs(shared) do
            if count >= MAX then break end
            local model, label
            if type(v) == 'table' then
                model = v.model or v.hash or (type(key) == 'string' and key) or nil
                if model then
                    model = tostring(model)
                    label = v.name or v.label or model
                    if v.brand and tostring(v.brand) ~= '' then
                        label = tostring(v.brand) .. ' ' .. tostring(label)
                    end
                end
            elseif type(key) == 'string' then
                model = key
                label = tostring(v)
            end

            if model and model ~= '' then
                count = count + 1
                out[count] = { model = model, label = tostring(label or model) }
            end
        end

        table.sort(out, function(a, b)
            return tostring(a.label or a.model):lower() < tostring(b.label or b.model):lower()
        end)

        return out
    end)

    if ok and type(result) == 'table' then
        cb({ ok = true, vehicles = result, count = #result })
    else
        print(('[zyra_adminmenu] getQbVehicles error: %s'):format(tostring(result)))
        cb({ ok = false, vehicles = {}, count = 0, message = 'No se pudo leer el catálogo de vehículos' })
    end
end)



-- Send QBCore shared jobs list to NUI (for Assign Job modal)
RegisterNUICallback('getQbJobs', function(_, cb)
    local out = {}
    local shared = QBCore and QBCore.Shared and QBCore.Shared.Jobs or {}

    for name, job in pairs(shared) do
        if name and job then
            local gradesOut = {}
            local grades = job.grades or {}
            for grade, g in pairs(grades) do
                local gnum = tonumber(grade)
                if gnum ~= nil then
                    table.insert(gradesOut, {
                        grade = gnum,
                        label = (g and g.name) or ('Grade ' .. tostring(gnum))
                    })
                end
            end
            table.sort(gradesOut, function(a,b) return (a.grade or 0) < (b.grade or 0) end)

            table.insert(out, {
                name = name,
                label = job.label or name,
                grades = gradesOut
            })
        end
    end

    table.sort(out, function(a, b)
        return tostring(a.label or a.name) < tostring(b.label or b.name)
    end)

    cb({ jobs = out })
end)

RegisterNetEvent('zyra_adminpanel:client:announcement', function(payload)
    local title = payload and payload.title or ''
    local description = payload and payload.description or ''
    SendNUIMessage({ action = 'announcement', title = title, description = description })
end)

RegisterNetEvent('zyra_adminpanel:client:trackerWarning', function(payload)
    local title = payload and payload.title or 'Aviso administrativo'
    local description = payload and payload.description or ''
    SendNUIMessage({ action = 'trackerWarning', title = title, description = description })
end)

RegisterNetEvent('zyra_adminpanel:client:forceHeal', function()
    local ped = PlayerPedId()
    local maxHealth = GetEntityMaxHealth(ped)
    if maxHealth < 200 then maxHealth = 200 end
    SetEntityHealth(ped, maxHealth)
    SetPedArmour(ped, 100)
    ClearPedBloodDamage(ped)
    ResetPedVisibleDamage(ped)
    ClearPedLastWeaponDamage(ped)
end)

RegisterNetEvent('zyra_adminpanel:client:clearLocalArea', function(x, y, z, radius, mode)
    x, y, z, radius = tonumber(x), tonumber(y), tonumber(z), tonumber(radius or 30.0)
    if not x or not y or not z then return end
    ClearAreaOfPeds(x, y, z, radius, 1)
    ClearAreaOfVehicles(x, y, z, radius, false, false, false, false, false)
    ClearAreaOfObjects(x, y, z, radius, 0)
    if mode == 'hard' then
        ClearAreaOfEverything(x, y, z, radius, false)
        ClearAreaOfProjectiles(x, y, z, radius, 0)
    end
end)

RegisterNetEvent('zyra_adminpanel:client:clearLocalPickups', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_PISTOL`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_COMBATPISTOL`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_APPISTOL`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_MICROSMG`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_SMG`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_ASSAULTRIFLE`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_CARBINERIFLE`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_ADVANCEDRIFLE`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_MG`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_COMBATMG`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_PUMPSHOTGUN`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_SAWNOFFSHOTGUN`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_ASSAULTSHOTGUN`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_SNIPERRIFLE`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_HEAVYSNIPER`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_GRENADELAUNCHER`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_RPG`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_MINIGUN`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_GRENADE`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_STICKYBOMB`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_SMOKEGRENADE`)
    RemoveAllPickupsOfType(`PICKUP_WEAPON_MOLOTOV`)
    ClearAreaOfProjectiles(c.x, c.y, c.z, 500.0, 0)
end)

RegisterNUICallback('saveQuickBind', function(data, cb)
    local actionName = tostring((data and data.actionName) or '')
    local newKey = normalizeBindKey(data and data.key)

    if actionName == '' or not newKey or not quickBinds[actionName] then
        cb({ ok = false, message = 'Datos inválidos' })
        return
    end

    local oldKey = quickBinds[actionName]
    if oldKey and oldKey ~= newKey then
        unbindKeyboardKey(oldKey)
    end

    quickBinds[actionName] = newKey
    SetResourceKvp(('zyra_quickbind_%s'):format(actionName), newKey)

    local commandName = ({ noclip = 'zyra_qa_noclip', invisibility = 'zyra_qa_invisibility', deletecar = 'zyra_qa_deletecar' })[actionName]
    if commandName then
        bindKeyboardKey(newKey, commandName)
    end

    cb({ ok = true, binds = quickBinds })
end)

RegisterNUICallback('closeQuickMenu', function(_, cb)
    closeQuickMenu()
    cb({ ok = true })
end)

-- Extended Quick Menu helpers
local function drawInspectorText(text)
    SetTextFont(4)
    SetTextScale(0.35, 0.35)
    SetTextColour(255, 220, 120, 255)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.5, 0.88)
end

local function getClosestVehicleAny(ped, radius)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and DoesEntityExist(veh) then return veh end
    local c = GetEntityCoords(ped)
    veh = GetClosestVehicle(c.x, c.y, c.z, radius or 12.0, 0, 71)
    if veh ~= 0 and DoesEntityExist(veh) then return veh end
    return 0
end

local function rememberTpOrigin()
    local ped = PlayerPedId()
    lastTpCoords = GetEntityCoords(ped)
end

-- Quick Teleport Locations Callback
RegisterNUICallback('quickTeleport', function(data, cb)
    local coords = data and data.coords
    if coords and coords.x and coords.y and coords.z then
        local ped = PlayerPedId()
        rememberTpOrigin()
        local veh = GetVehiclePedIsIn(ped, false)
        local entity = (veh ~= 0 and DoesEntityExist(veh)) and veh or ped
        SetEntityCoords(entity, coords.x + 0.0, coords.y + 0.0, coords.z + 0.0, false, false, false, false)
        QBCore.Functions.Notify('Teletransportado a ' .. tostring(data.label or 'Ubicación'), 'success')
    end
    cb({ ok = true })
end)

-- Quick Time Callback
RegisterNUICallback('quickTime', function(data, cb)
    local timeStr = tostring((data and data.time) or '12:00')
    local h = tonumber(timeStr:match('^(%d+)')) or 12
    NetworkOverrideClockTime(h, 0, 0)
    TriggerServerEvent('qb-weathersync:server:setTime', h, 0)
    TriggerServerEvent('vSync:requestSync')
    TriggerServerEvent('cd_easytime:ToggleSync', false)
    QBCore.Functions.Notify('Hora fijada a ' .. timeStr, 'info')
    cb({ ok = true })
end)

-- Quick Weather Callback
RegisterNUICallback('quickWeather', function(data, cb)
    local w = tostring((data and data.weather) or 'Limpiar')
    local map = { Limpiar = 'CLEAR', Soleado = 'EXTRASUNNY', Lluvia = 'RAIN', Niebla = 'FOGGY', Nieve = 'XMAS' }
    local typeStr = map[w] or 'CLEAR'
    SetWeatherTypePersist(typeStr)
    SetWeatherTypeNowPersist(typeStr)
    SetWeatherTypeNow(typeStr)
    TriggerServerEvent('qb-weathersync:server:setWeather', typeStr)
    TriggerServerEvent('vSync:requestSync')
    TriggerServerEvent('cd_easytime:ToggleSync', false)
    TriggerEvent('qb-weathersync:client:EnableSync', false)
    QBCore.Functions.Notify('Clima cambiado a ' .. w .. ' (' .. typeStr .. ')', 'info')
    cb({ ok = true })
end)

-- Live Coordinates HUD Thread
local function startCoordsThread()
    CreateThread(function()
        while showcoordsEnabled do
            local ped = PlayerPedId()
            local coords = GetEntityCoords(ped)
            local heading = GetEntityHeading(ped)

            local textV3 = string.format("vector3(%.2f, %.2f, %.2f)", coords.x, coords.y, coords.z)
            local textV4 = string.format("vector4(%.2f, %.2f, %.2f, %.2f)", coords.x, coords.y, coords.z, heading)

            SendNUIMessage({
                action = 'updateLiveCoordsHUD',
                enabled = true,
                v3 = textV3,
                v4 = textV4,
                heading = string.format("%.1f°", heading)
            })

            Wait(150)
        end

        SendNUIMessage({
            action = 'updateLiveCoordsHUD',
            enabled = false
        })
    end)
end

-- Quick Copy Coords Callback
RegisterNUICallback('quickCopyCoords', function(data, cb)
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local h = GetEntityHeading(ped)
    local cType = tostring((data and data.type) or 'Vector3')
    local explicit = data and data.text
    local v3Str = string.format('vector3(%.2f, %.2f, %.2f)', c.x, c.y, c.z)
    local v4Str = string.format('vector4(%.2f, %.2f, %.2f, %.2f)', c.x, c.y, c.z, h)
    local formatted = explicit or ((cType == 'Vector4') and v4Str or v3Str)

    SendNUIMessage({
        action = 'addCoordsHistory',
        v3 = v3Str,
        v4 = v4Str,
        copyText = formatted,
        raw = { x = c.x, y = c.y, z = c.z }
    })

    QBCore.Functions.Notify('Coordenadas copiadas: ' .. formatted, 'success')
    cb({ ok = true, coords = formatted, v3 = v3Str, v4 = v4Str, raw = { x = c.x, y = c.y, z = c.z } })
end)

-- Open Admin Menu Tablet from Quick Menu
RegisterNUICallback('openAdminMenu', function(_, cb)
    closeQuickMenu()
    setNui(true, 'dashboard')
    cb({ ok = true })
end)

-- Open Quick Menu (F7) from NUI / Tablet
RegisterNUICallback('openQuickMenu', function(_, cb)
    setNui(false)
    SendNUIMessage({ action = "setVisible", visible = false })
    openQuickMenu()
    cb({ ok = true })
end)

-- Quick Actions Handler
RegisterNUICallback('quickAction', function(data, cb)
    local act = tostring((data and data.action) or (data and data.actionName) or '')
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if act == 'noclip' then
        setNoclip(not noclipEnabled)
    elseif act == 'invisibility' then
        setInvisibility(not invisibilityEnabled)
    elseif act == 'kill' then
        SetEntityHealth(ped, 0)
        QBCore.Functions.Notify('Jugador ejecutado', 'error')
    elseif act == 'revive' then
        local mySid = GetPlayerServerId(PlayerId())
        TriggerEvent('zyra_adminpanel:client:forceHeal')
        TriggerServerEvent('zyra_adminpanel:server:revivePlayer', mySid)
        TriggerEvent('hospital:client:Revive')
        TriggerEvent('esx_ambulancejob:revive')
        TriggerEvent('wasabi_bridge:revive')
        QBCore.Functions.Notify('Revivido con éxito', 'success')
    elseif act == 'heal' then
        TriggerEvent('zyra_adminpanel:client:forceHeal')
        QBCore.Functions.Notify('Salud restaurada', 'success')
    elseif act == 'givekeys' then
        local closeVeh = getClosestVehicleAny(ped, 8.0)
        if closeVeh ~= 0 then
            local plate = GetVehicleNumberPlateText(closeVeh)
            TriggerEvent('vehiclekeys:client:SetOwner', plate)
            TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)
            TriggerEvent('qb-vehiclekeys:client:AddKeys', plate)
            TriggerEvent('wasabi_carlock:addKey', plate)
            QBCore.Functions.Notify('Llaves obtenidas para el vehículo [' .. tostring(plate) .. ']', 'success')
        else
            QBCore.Functions.Notify('No hay vehículo cercano.', 'error')
        end
    elseif act == 'unlockveh' then
        local closeVeh = getClosestVehicleAny(ped, 8.0)
        if closeVeh ~= 0 then
            requestEntityControl(closeVeh, 1500)
            SetVehicleDoorsLocked(closeVeh, 1)
            SetVehicleDoorsLockedForAllPlayers(closeVeh, false)
            SetVehicleDoorsLockedForPlayer(closeVeh, PlayerId(), false)
            QBCore.Functions.Notify('Puertas del vehículo desbloqueadas', 'success')
        else
            QBCore.Functions.Notify('No hay vehículo cercano.', 'error')
        end
    elseif act == 'fixveh' then
        local closeVeh = getClosestVehicleAny(ped, 8.0)
        if closeVeh ~= 0 and fixVehicleEntity(closeVeh) then
            QBCore.Functions.Notify('Vehículo reparado', 'success')
        else
            QBCore.Functions.Notify('No hay vehículo cercano.', 'error')
        end
    elseif act == 'flipveh' then
        local closeVeh = getClosestVehicleAny(ped, 8.0)
        if closeVeh ~= 0 then
            requestEntityControl(closeVeh, 1500)
            SetVehicleOnGroundProperly(closeVeh)
            QBCore.Functions.Notify('Vehículo enderezado', 'success')
        else
            QBCore.Functions.Notify('No hay vehículo cercano.', 'error')
        end
    elseif act == 'delveh' or act == 'deletecar' then
        -- Borrado de TODOS los vehículos del servidor (no solo el cercano)
        TriggerServerEvent('zyra_adminpanel:server:purgeVehicles')
        QBCore.Functions.Notify('Eliminando todos los vehículos del servidor...', 'info')
    elseif act == 'tpback' then
        local back = lastTpCoords or (spectateReturn and spectateReturn.coords) or nil
        if back then
            SetEntityCoords(ped, back.x, back.y, back.z, false, false, false, false)
            QBCore.Functions.Notify('Teletransportado a la posición anterior', 'success')
        else
            QBCore.Functions.Notify('No hay posición previa registrada', 'error')
        end
    elseif act == 'cleanveh' then
        local closeVeh = getClosestVehicleAny(ped, 8.0)
        if closeVeh ~= 0 then
            requestEntityControl(closeVeh, 1500)
            SetVehicleDirtLevel(closeVeh, 0.0)
            WashDecalsFromVehicle(closeVeh, 1.0)
            QBCore.Functions.Notify('Vehículo lavado y limpiado', 'success')
        else
            QBCore.Functions.Notify('No hay vehículo cercano.', 'error')
        end
    elseif act == 'tpm' then
        local blip = GetFirstBlipInfoId(8)
        if DoesBlipExist(blip) then
            rememberTpOrigin()
            local coord = GetBlipInfoIdCoord(blip)
            local entity = (veh ~= 0 and DoesEntityExist(veh)) and veh or ped
            for height = 1, 1000 do
                SetEntityCoords(entity, coord.x, coord.y, height + 0.0, false, false, false, false)
                local found, groundZ = GetGroundZFor_3dCoord(coord.x, coord.y, height + 0.0, false)
                if found then
                    SetEntityCoords(entity, coord.x, coord.y, groundZ, false, false, false, false)
                    break
                end
                Wait(0)
            end
            QBCore.Functions.Notify('Teletransportado al marcador', 'success')
        else
            QBCore.Functions.Notify('No hay ningún punto marcado en el mapa', 'error')
        end
    elseif act == 'armor' then
        SetPedArmour(ped, 100)
        QBCore.Functions.Notify('Armadura al 100%', 'success')
    elseif act == 'clearinv' then
        TriggerServerEvent('zyra_adminpanel:server:clearInventory', GetPlayerServerId(PlayerId()))
        QBCore.Functions.Notify('Inventario vaciado', 'success')
    elseif act == 'refillammo' then
        local w = GetSelectedPedWeapon(ped)
        if w and w ~= `WEAPON_UNARMED` then
            SetPedAmmo(ped, w, 250)
            AddAmmoToPed(ped, w, 250)
            QBCore.Functions.Notify('Munición recargada', 'success')
        else
            QBCore.Functions.Notify('No tienes un arma en la mano', 'error')
        end
    elseif act == 'purgeworldcars' then
        TriggerServerEvent('zyra_adminpanel:server:purgeVehicles')
        QBCore.Functions.Notify('Purga de vehículos en todo el servidor...', 'info')
    elseif act == 'purgeworldpeds' then
        TriggerServerEvent('zyra_adminpanel:server:purgePeds')
        QBCore.Functions.Notify('Purga de PNJ en todo el servidor...', 'info')
    elseif act == 'purgeworldprops' then
        TriggerServerEvent('zyra_adminpanel:server:purgeProps')
        QBCore.Functions.Notify('Purga de props en todo el servidor...', 'info')
    elseif act == 'blackout' then
        TriggerServerEvent('zyra_adminpanel:server:toggleBlackout')
        QBCore.Functions.Notify('Alternando blackout del servidor...', 'info')
    elseif act == 'bringall' then
        TriggerServerEvent('zyra_adminpanel:server:bringAll')
        QBCore.Functions.Notify('Trayendo a todos los jugadores...', 'info')
    elseif act == 'revivezone' then
        local c = GetEntityCoords(ped)
        TriggerServerEvent('zyra_adminpanel:server:reviveZone', c.x, c.y, c.z, 50.0)
        QBCore.Functions.Notify('Reviviendo jugadores en 50m...', 'success')
    elseif act == 'healzone' then
        local c = GetEntityCoords(ped)
        TriggerServerEvent('zyra_adminpanel:server:healZone', c.x, c.y, c.z, 50.0)
        QBCore.Functions.Notify('Curando jugadores en 50m...', 'success')
    elseif act == 'kickall' then
        TriggerServerEvent('zyra_adminpanel:server:kickAll', 'Expulsión masiva por administración')
        QBCore.Functions.Notify('Expulsando a todos los jugadores...', 'error')
    elseif act == 'clearall' then
        TriggerServerEvent('zyra_adminpanel:server:purgeVehicles')
        TriggerServerEvent('zyra_adminpanel:server:purgePeds')
        TriggerServerEvent('zyra_adminpanel:server:purgeProps')
        TriggerEvent('zyra_adminpanel:client:clearLocalPickups')
        QBCore.Functions.Notify('CLEAR ALL: purga masiva del servidor ejecutada', 'error')
    elseif act == 'panicmode' then
        TriggerServerEvent('zyra_adminpanel:server:panicMode')
        QBCore.Functions.Notify('Modo pánico alternado', 'error')
    elseif act == 'deleteraycast' then
        local targetEntity = GetEntityInCrosshair()
        if targetEntity and DoesEntityExist(targetEntity) then
            local netId = NetworkGetNetworkIdFromEntity(targetEntity)
            if netId and netId ~= 0 then
                TriggerServerEvent('zyra_adminpanel:server:deleteNetEntity', netId)
            end
            requestEntityControl(targetEntity, 1500)
            SetEntityAsMissionEntity(targetEntity, true, true)
            DeleteEntity(targetEntity)
            QBCore.Functions.Notify('Entidad apuntada eliminada', 'success')
        else
            QBCore.Functions.Notify('No se detectó ninguna entidad frente a la mira', 'error')
        end
    elseif act == 'softclear' then
        local c = GetEntityCoords(ped)
        TriggerServerEvent('zyra_adminpanel:server:clearArea', c.x, c.y, c.z, 30.0, 'soft')
        QBCore.Functions.Notify('Soft Clear área (30m) solicitado al servidor', 'success')
    elseif act == 'hardclear' then
        local c = GetEntityCoords(ped)
        TriggerServerEvent('zyra_adminpanel:server:clearArea', c.x, c.y, c.z, 150.0, 'hard')
        QBCore.Functions.Notify('Hard Clear área (150m) solicitado al servidor', 'error')
    elseif act == 'droppedweapons' then
        TriggerEvent('zyra_adminpanel:client:clearLocalPickups')
        local c = GetEntityCoords(ped)
        TriggerServerEvent('zyra_adminpanel:server:clearArea', c.x, c.y, c.z, 500.0, 'soft')
        QBCore.Functions.Notify('Limpiando armas/objetos caídos...', 'success')
    elseif act == 'clothing' then
        closeQuickMenu()
        local menu = tostring(Config.ClothingMenu or 'qb-clothing')
        if menu == 'illenium-appearance' then
            TriggerEvent('illenium-appearance:client:openClothingShop')
        else
            TriggerEvent('qb-clothing:client:openMenu')
            TriggerEvent('illenium-appearance:client:openClothingShop')
        end
    elseif act == 'inventory' then
        closeQuickMenu()
        TriggerEvent('inventory:client:OpenInventory')
        TriggerEvent('ox_inventory:openInventory')
        pcall(function()
            if GetResourceState('ox_inventory') == 'started' then
                exports.ox_inventory:openInventory('player')
            end
        end)
    elseif act == 'spawnveh' then
        -- handled by NUI modal
    elseif act == 'multistream' then
        -- handled by NUI
    end
    cb({ ok = true })
end)

-- Quick Toggles Handler
RegisterNUICallback('quickToggle', function(data, cb)
    local toggle = tostring((data and data.toggle) or '')
    local ped = PlayerPedId()

    if toggle == 'noclip' then
        setNoclip(not noclipEnabled)
    elseif toggle == 'invisibility' then
        setInvisibility(not invisibilityEnabled)
    elseif toggle == 'tags' then
        tagsEnabled = not tagsEnabled
        if tagsEnabled then startTagsThread() end
        if not tagsEnabled then removeAllGamerTags() end
        QBCore.Functions.Notify('Nombres de jugadores: ' .. (tagsEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'godmode' then
        godmodeEnabled = not godmodeEnabled
        SetEntityInvincible(ped, godmodeEnabled)
        SetPlayerInvincible(PlayerId(), godmodeEnabled)
        QBCore.Functions.Notify('Modo Dios: ' .. (godmodeEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'nightvision' then
        nightvisionEnabled = not nightvisionEnabled
        SetNightvision(nightvisionEnabled)
        QBCore.Functions.Notify('Visión Nocturna: ' .. (nightvisionEnabled and 'Activada' or 'Desactivada'), 'info')
    elseif toggle == 'thermalvision' then
        thermalvisionEnabled = not thermalvisionEnabled
        SetSeethrough(thermalvisionEnabled)
        QBCore.Functions.Notify('Visión Térmica: ' .. (thermalvisionEnabled and 'Activada' or 'Desactivada'), 'info')
    elseif toggle == 'superjump' then
        superjumpEnabled = not superjumpEnabled
        if superjumpEnabled then
            CreateThread(function()
                while superjumpEnabled do
                    SetSuperJumpThisFrame(PlayerId())
                    Wait(0)
                end
            end)
        end
        QBCore.Functions.Notify('Super Salto: ' .. (superjumpEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'infammo' then
        infammoEnabled = not infammoEnabled
        SetPedInfiniteAmmoClip(ped, infammoEnabled)
        QBCore.Functions.Notify('Munición Infinita: ' .. (infammoEnabled and 'Activada' or 'Desactivada'), 'info')
    elseif toggle == 'speedboost' then
        speedboostMult = speedboostMult >= 2.0 and 1.0 or (speedboostMult == 1.5 and 2.0 or 1.5)
        SetRunSprintMultiplierForPlayer(PlayerId(), speedboostMult)
        SetSwimMultiplierForPlayer(PlayerId(), speedboostMult)
        QBCore.Functions.Notify('Speed Boost: ' .. tostring(speedboostMult) .. 'x', 'info')
    elseif toggle == 'duty' then
        TriggerServerEvent('QBCore:ToggleDuty')
        TriggerEvent('QBCore:Client:ToggleDuty')
        TriggerServerEvent('qbx_duty:server:toggle')
        QBCore.Functions.Notify('Estado de servicio alternado', 'info')
    elseif toggle == 'streamermode' then
        streamerModeEnabled = not streamerModeEnabled
        SendNUIMessage({ action = 'setStreamerMode', enabled = streamerModeEnabled })
        if streamerModeEnabled and tagsEnabled then
            tagsEnabled = false
            removeAllGamerTags()
        end
        QBCore.Functions.Notify('Modo Streamer: ' .. (streamerModeEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'infstamina' then
        infstaminaEnabled = not infstaminaEnabled
        if infstaminaEnabled then
            CreateThread(function()
                while infstaminaEnabled do
                    RestorePlayerStamina(PlayerId(), 1.0)
                    Wait(500)
                end
            end)
        end
        QBCore.Functions.Notify('Estamina Infinita: ' .. (infstaminaEnabled and 'Activada' or 'Desactivada'), 'info')
    elseif toggle == 'nofalldamage' then
        nofalldamageEnabled = not nofalldamageEnabled
        if nofalldamageEnabled then
            CreateThread(function()
                while nofalldamageEnabled do
                    local p = PlayerPedId()
                    SetPedCanRagdoll(p, false)
                    SetEntityProofs(p, false, false, false, true, false, false, false, false)
                    Wait(250)
                end
                local p = PlayerPedId()
                SetPedCanRagdoll(p, true)
                SetEntityProofs(p, false, false, false, false, false, false, false, false)
            end)
        end
        QBCore.Functions.Notify('Ignorar Daño de Caída: ' .. (nofalldamageEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'enginealwayson' then
        enginealwaysonEnabled = not enginealwaysonEnabled
        if enginealwaysonEnabled then
            CreateThread(function()
                while enginealwaysonEnabled do
                    local v = GetVehiclePedIsIn(PlayerPedId(), false)
                    if v ~= 0 and DoesEntityExist(v) then
                        SetVehicleEngineOn(v, true, true, false)
                        SetVehicleUndriveable(v, false)
                    end
                    Wait(400)
                end
            end)
        end
        QBCore.Functions.Notify('Vehículo Encendido Permanente: ' .. (enginealwaysonEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'headlight' then
        headlightEnabled = not headlightEnabled
        if headlightEnabled then
            CreateThread(function()
                while headlightEnabled do
                    local p = PlayerPedId()
                    local coords = GetEntityCoords(p)
                    local forward = GetEntityForwardVector(p)
                    DrawSpotLight(
                        coords.x, coords.y, coords.z + 0.55,
                        forward.x, forward.y, forward.z,
                        255, 255, 240, 45.0, 8.0, 1.0, 18.0, 1.0
                    )
                    Wait(0)
                end
            end)
        end
        QBCore.Functions.Notify('Luz Frontal: ' .. (headlightEnabled and 'Activada' or 'Desactivada'), 'info')
    elseif toggle == 'inspector' then
        inspectorEnabled = not inspectorEnabled
        if inspectorEnabled then
            CreateThread(function()
                while inspectorEnabled do
                    local ent = GetEntityInCrosshair()
                    if ent and DoesEntityExist(ent) then
                        local model = GetEntityModel(ent)
                        local et = GetEntityType(ent)
                        local typeName = ({ [0] = 'None', [1] = 'Ped', [2] = 'Vehículo', [3] = 'Objeto' })[et] or tostring(et)
                        local c = GetEntityCoords(ent)
                        local netId = NetworkGetNetworkIdFromEntity(ent)
                        drawInspectorText(('%s | model:%s | net:%s | %.1f, %.1f, %.1f'):format(
                            typeName, tostring(model), tostring(netId), c.x, c.y, c.z
                        ))
                    else
                        drawInspectorText('Inspector: sin entidad en la mira')
                    end
                    Wait(0)
                end
            end)
        end
        QBCore.Functions.Notify('Inspector de Entidades: ' .. (inspectorEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'showcoords' then
        showcoordsEnabled = not showcoordsEnabled
        if showcoordsEnabled then startCoordsThread() end
        QBCore.Functions.Notify('Coordenadas en Vivo: ' .. (showcoordsEnabled and 'Activado' or 'Desactivado'), 'info')
    elseif toggle == 'skeletonplayers' then
        skeletonPlayersEnabled = not skeletonPlayersEnabled
        if skeletonPlayersEnabled or skeletonNpcsEnabled then startSkeletonThread() end
        QBCore.Functions.Notify('Esqueletos jugadores: ' .. (skeletonPlayersEnabled and 'ON' or 'OFF'), 'info')
    elseif toggle == 'skeletonnpcs' then
        skeletonNpcsEnabled = not skeletonNpcsEnabled
        if skeletonPlayersEnabled or skeletonNpcsEnabled then startSkeletonThread() end
        QBCore.Functions.Notify('Esqueletos NPC: ' .. (skeletonNpcsEnabled and 'ON' or 'OFF'), 'info')
    elseif toggle == 'aimbot' then
        -- Solo staff con acceso al quick menu (ya validado al abrir el menú)
        aimbotEnabled = not aimbotEnabled
        if aimbotEnabled then startAimbotThread() end
        QBCore.Functions.Notify('Aimbot staff: ' .. (aimbotEnabled and 'ON (apunta con RMB)' or 'OFF'), aimbotEnabled and 'error' or 'info')
    elseif toggle == 'flyingpunch' then
        flyingPunchEnabled = not flyingPunchEnabled
        if flyingPunchEnabled then startFlyingPunchThread() end
        QBCore.Functions.Notify('Puñetazo volador: ' .. (flyingPunchEnabled and 'ON' or 'OFF'), flyingPunchEnabled and 'error' or 'info')
    elseif toggle == 'yeetcars' then
        yeetCarsEnabled = not yeetCarsEnabled
        if yeetCarsEnabled then startYeetCarsThread() end
        QBCore.Functions.Notify('Coger coches / volando: ' .. (yeetCarsEnabled and 'ON (E cerca del coche)' or 'OFF'), yeetCarsEnabled and 'error' or 'info')
    end
    cb({ ok = true })
end)

-- Staff Visuals: skeleton ESP + aimbot (solo accesible vía Quick Menu whitelist)
local SKELETON_PAIRS = {
    {31086, 39317}, {39317, 57597}, {57597, 23553}, {23553, 24816}, {24816, 24817}, {24817, 24818},
    {24818, 10706}, {10706, 40269}, {40269, 28252}, {28252, 57005},
    {24818, 64729}, {64729, 45509}, {45509, 61163}, {61163, 18905},
    {24817, 11816},
    {11816, 58271}, {58271, 63931}, {63931, 14201},
    {11816, 51826}, {51826, 36864}, {36864, 52301},
}

local function drawSkeletonOnPed(ped, r, g, b, a)
    if not ped or ped == 0 or not DoesEntityExist(ped) or IsEntityDead(ped) then return end
    for i = 1, #SKELETON_PAIRS do
        local aBone, bBone = SKELETON_PAIRS[i][1], SKELETON_PAIRS[i][2]
        local c1 = GetPedBoneCoords(ped, aBone, 0.0, 0.0, 0.0)
        local c2 = GetPedBoneCoords(ped, bBone, 0.0, 0.0, 0.0)
        DrawLine(c1.x, c1.y, c1.z, c2.x, c2.y, c2.z, r, g, b, a)
    end
end

local skeletonThreadRunning = false
function startSkeletonThread()
    if skeletonThreadRunning then return end
    skeletonThreadRunning = true
    CreateThread(function()
        while skeletonPlayersEnabled or skeletonNpcsEnabled do
            local myPed = PlayerPedId()
            local myCoords = GetEntityCoords(myPed)
            local handle, ped = FindFirstPed()
            local success = true
            while success do
                if ped ~= myPed and DoesEntityExist(ped) and not IsEntityDead(ped) then
                    local dist = #(GetEntityCoords(ped) - myCoords)
                    if dist < 120.0 then
                        local isPlayer = IsPedAPlayer(ped)
                        if isPlayer and skeletonPlayersEnabled then
                            drawSkeletonOnPed(ped, 255, 255, 255, 220)
                        elseif (not isPlayer) and skeletonNpcsEnabled then
                            drawSkeletonOnPed(ped, 180, 180, 180, 180)
                        end
                    end
                end
                success, ped = FindNextPed(handle)
            end
            EndFindPed(handle)
            Wait(0)
        end
        skeletonThreadRunning = false
    end)
end

local function getClosestVisiblePed(maxDist, playersOnly)
    local myPed = PlayerPedId()
    local myCoords = GetEntityCoords(myPed)
    local closest, closestDist = nil, maxDist or 80.0
    local handle, ped = FindFirstPed()
    local success = true
    while success do
        if ped ~= myPed and DoesEntityExist(ped) and not IsEntityDead(ped) then
            local isPlayer = IsPedAPlayer(ped)
            if (not playersOnly) or isPlayer then
                local dist = #(GetEntityCoords(ped) - myCoords)
                if dist < closestDist and HasEntityClearLosToEntity(myPed, ped, 17) then
                    closest = ped
                    closestDist = dist
                end
            end
        end
        success, ped = FindNextPed(handle)
    end
    EndFindPed(handle)
    return closest
end

local aimbotThreadRunning = false
function startAimbotThread()
    if aimbotThreadRunning then return end
    aimbotThreadRunning = true
    CreateThread(function()
        while aimbotEnabled do
            if IsPlayerFreeAiming(PlayerId()) or IsControlPressed(0, 25) then
                local target = getClosestVisiblePed(70.0, false)
                if target then
                    local bone = GetPedBoneCoords(target, 31086, 0.0, 0.0, 0.0)
                    local cam = GetGameplayCamCoord()
                    local dx = bone.x - cam.x
                    local dy = bone.y - cam.y
                    local dz = bone.z - cam.z
                    local dist2d = math.sqrt(dx * dx + dy * dy) + 0.0001
                    local heading = GetHeadingFromVector_2d(dx, dy)
                    local pitch = math.deg(math.atan(dz / dist2d))
                    local pedHeading = GetEntityHeading(PlayerPedId())
                    local relH = ((heading - pedHeading + 180.0) % 360.0) - 180.0
                    SetGameplayCamRelativeHeading(relH)
                    SetGameplayCamRelativePitch(pitch, 1.0)
                end
            end
            Wait(0)
        end
        aimbotThreadRunning = false
    end)
end

local flyingPunchThreadRunning = false
local lastFlyingPunchAt = 0
function startFlyingPunchThread()
    if flyingPunchThreadRunning then return end
    flyingPunchThreadRunning = true
    CreateThread(function()
        while flyingPunchEnabled do
            local me = PlayerPedId()
            if IsPedPerformingMeleeAction(me) or IsControlJustPressed(0, 24) or IsDisabledControlJustPressed(0, 24) then
                local now = GetGameTimer()
                if now - lastFlyingPunchAt > 350 then
                    local target = GetMeleeTargetForPed(me)
                    if (not target or target == 0 or not DoesEntityExist(target)) then
                        -- fallback: ped más cercano delante
                        local coords = GetEntityCoords(me)
                        local forward = GetEntityForwardVector(me)
                        local handle, ped = FindFirstPed()
                        local ok = true
                        local best, bestDist = nil, 2.8
                        while ok do
                            if ped ~= me and DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
                                local pcoords = GetEntityCoords(ped)
                                local dist = #(pcoords - coords)
                                if dist < bestDist then
                                    local toPed = pcoords - coords
                                    local dot = (toPed.x * forward.x + toPed.y * forward.y + toPed.z * forward.z)
                                    if dot > 0.15 then
                                        best = ped
                                        bestDist = dist
                                    end
                                end
                            end
                            ok, ped = FindNextPed(handle)
                        end
                        EndFindPed(handle)
                        target = best
                    end

                    if target and target ~= 0 and DoesEntityExist(target) and IsEntityAPed(target) then
                        lastFlyingPunchAt = now
                        local myCoords = GetEntityCoords(me)
                        local tCoords = GetEntityCoords(target)
                        local dir = tCoords - myCoords
                        local len = #(dir)
                        if len < 0.001 then
                            dir = GetEntityForwardVector(me)
                            len = 1.0
                        end
                        dir = dir / len

                        -- Impulso fuerte hacia atrás/arriba
                        local power = 85.0
                        local up = 42.0
                        SetPedToRagdoll(target, 2500, 2500, 0, false, false, false)
                        SetEntityVelocity(target, dir.x * power, dir.y * power, up)
                        ApplyForceToEntity(target, 1, dir.x * power, dir.y * power, up, 0.0, 0.0, 0.0, 0, false, true, true, false, true)

                        -- Si es jugador, sincronizar impulso por red
                        if IsPedAPlayer(target) then
                            local sid = GetPlayerServerId(NetworkGetPlayerIndexFromPed(target))
                            if sid and sid > 0 then
                                TriggerServerEvent('zyra_adminpanel:server:flyingPunch', sid, dir.x, dir.y, dir.z, power, up)
                            end
                        end
                    end
                end
            end
            Wait(0)
        end
        flyingPunchThreadRunning = false
    end)
end

RegisterNetEvent('zyra_adminpanel:client:flyingPunch', function(dx, dy, dz, power, up)
    local ped = PlayerPedId()
    power = tonumber(power) or 85.0
    up = tonumber(up) or 42.0
    dx, dy, dz = tonumber(dx) or 0.0, tonumber(dy) or 0.0, tonumber(dz) or 0.0
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.001 then
        local f = GetEntityForwardVector(ped)
        dx, dy, dz = f.x, f.y, f.z
        len = 1.0
    end
    dx, dy, dz = dx / len, dy / len, dz / len
    SetPedToRagdoll(ped, 2500, 2500, 0, false, false, false)
    SetEntityVelocity(ped, dx * power, dy * power, up)
    ApplyForceToEntity(ped, 1, dx * power, dy * power, up, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
end)

local yeetCarsThreadRunning = false
local lastYeetCarAt = 0
local grabbedYeetVeh = 0

local function getYeetTargetVehicle(ped)
    local inVeh = GetVehiclePedIsIn(ped, false)
    if inVeh ~= 0 and DoesEntityExist(inVeh) then return inVeh end

    local coords = GetEntityCoords(ped)
    local forward = GetEntityForwardVector(ped)
    local closest = GetClosestVehicle(coords.x, coords.y, coords.z, 7.0, 0, 71)
    if closest ~= 0 and DoesEntityExist(closest) then
        local vcoords = GetEntityCoords(closest)
        local toVeh = vcoords - coords
        local dist = #toVeh
        if dist < 7.0 then
            local dot = toVeh.x * forward.x + toVeh.y * forward.y + toVeh.z * forward.z
            if dist < 2.5 or dot > 0.0 then
                return closest
            end
        end
    end

    -- Raycast delante por si el GetClosest falla
    local cam = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local pitch = math.rad(rot.x)
    local yaw = math.rad(rot.z)
    local dir = vector3(-math.sin(yaw) * math.abs(math.cos(pitch)), math.cos(yaw) * math.abs(math.cos(pitch)), math.sin(pitch))
    local dest = cam + (dir * 12.0)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, dest.x, dest.y, dest.z, 10, ped, 0)
    local _, hit, _, _, ent = GetShapeTestResult(ray)
    if hit == 1 and ent and ent ~= 0 and DoesEntityExist(ent) and IsEntityAVehicle(ent) then
        return ent
    end
    return 0
end

local function yeetVehicleEntity(veh, ped)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    requestEntityControl(veh, 1200)

    local forward = GetEntityForwardVector(ped)
    local power = 95.0
    local up = 55.0

    SetVehicleOnGroundProperly(veh)
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleEngineOn(veh, false, true, true)

    -- Sacudir ocupantes
    for seat = -1, GetVehicleMaxNumberOfPassengers(veh) - 1 do
        local occ = GetPedInVehicleSeat(veh, seat)
        if occ and occ ~= 0 and DoesEntityExist(occ) then
            SetPedToRagdoll(occ, 2000, 2000, 0, false, false, false)
            if IsPedAPlayer(occ) then
                local idx = NetworkGetPlayerIndexFromPed(occ)
                local sid = idx and GetPlayerServerId(idx) or 0
                if sid and sid > 0 then
                    TriggerServerEvent('zyra_adminpanel:server:flyingPunch', sid, forward.x, forward.y, forward.z, 60.0, 35.0)
                end
            end
        end
    end

    SetEntityVelocity(veh, forward.x * power, forward.y * power, up)
    ApplyForceToEntity(veh, 1, forward.x * power * 2.0, forward.y * power * 2.0, up * 1.4, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
    SetVehicleForwardSpeed(veh, power)

    local netId = NetworkGetNetworkIdFromEntity(veh)
    if netId and netId ~= 0 then
        TriggerServerEvent('zyra_adminpanel:server:yeetVehicle', netId, forward.x, forward.y, forward.z, power, up)
    end
    return true
end

function startYeetCarsThread()
    if yeetCarsThreadRunning then return end
    yeetCarsThreadRunning = true
    CreateThread(function()
        while yeetCarsEnabled do
            local ped = PlayerPedId()
            -- E = 38 | Attack = 24 | Melee = 140
            local pressed = IsControlJustPressed(0, 38) or IsDisabledControlJustPressed(0, 38)
                or IsControlJustPressed(0, 24) or IsControlJustPressed(0, 140)

            if pressed then
                local now = GetGameTimer()
                if now - lastYeetCarAt > 400 then
                    local veh = getYeetTargetVehicle(ped)
                    if veh ~= 0 then
                        lastYeetCarAt = now
                        -- mini “coger”: eleva un instante y luego lanza
                        requestEntityControl(veh, 800)
                        local coords = GetEntityCoords(veh)
                        SetEntityCoordsNoOffset(veh, coords.x, coords.y, coords.z + 1.2, false, false, false)
                        Wait(60)
                        if yeetVehicleEntity(veh, ped) then
                            QBCore.Functions.Notify('¡Coche mandado a volar!', 'success')
                        end
                    else
                        QBCore.Functions.Notify('No hay coche cerca para coger.', 'error')
                    end
                end
            end

            -- Hint en pantalla mientras esté activo
            SetTextFont(4)
            SetTextScale(0.32, 0.32)
            SetTextColour(255, 255, 255, 200)
            SetTextOutline()
            SetTextCentre(true)
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName('COGER COCHES: E / click cerca del vehículo')
            EndTextCommandDisplayText(0.5, 0.92)

            Wait(0)
        end
        yeetCarsThreadRunning = false
        grabbedYeetVeh = 0
    end)
end

RegisterNetEvent('zyra_adminpanel:client:yeetVehicle', function(netId, dx, dy, dz, power, up)
    netId = tonumber(netId)
    if not netId then return end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    power = tonumber(power) or 95.0
    up = tonumber(up) or 55.0
    dx, dy, dz = tonumber(dx) or 0.0, tonumber(dy) or 1.0, tonumber(dz) or 0.0
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.001 then len = 1.0 end
    dx, dy, dz = dx / len, dy / len, dz / len
    requestEntityControl(veh, 800)
    SetEntityVelocity(veh, dx * power, dy * power, up)
    ApplyForceToEntity(veh, 1, dx * power * 2.0, dy * power * 2.0, up * 1.4, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
end)

-- Quick Tuning Action Callback (Repair)
RegisterNUICallback('quickTuningAction', function(data, cb)
    local act = tostring(data and data.action)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if veh ~= 0 and DoesEntityExist(veh) then
        SetVehicleModKit(veh, 0)
        if act == 'repair' then
            SetVehicleFixed(veh)
            SetVehicleDeformationFixed(veh)
            SetVehicleUndriveable(veh, false)
            SetVehicleEngineHealth(veh, 1000.0)
            SetVehicleBodyHealth(veh, 1000.0)
            SetVehicleDirtLevel(veh, 0.0)
            QBCore.Functions.Notify('Vehículo reparado y limpiado', 'success')
            local updatedData = getVehicleTuningData(veh)
            cb({ ok = true, tuning = updatedData })
            return
        end
    end
    cb({ ok = false })
end)

-- Quick Tuning Mod Callback (Motor, Frenos, Suspensión, Armadura, Transmisión, Spoiler, Hood, BumperF)
RegisterNUICallback('quickTuningMod', function(data, cb)
    local modType = tonumber(data and data.modType)
    local dir = tonumber(data and data.direction) or 1
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if veh ~= 0 and DoesEntityExist(veh) and modType then
        SetVehicleModKit(veh, 0)
        local maxMods = GetNumVehicleMods(veh, modType)
        local current = GetVehicleMod(veh, modType)
        local nextLevel = current + dir
        if nextLevel >= maxMods then nextLevel = -1 end
        if nextLevel < -1 then nextLevel = maxMods - 1 end

        SetVehicleMod(veh, modType, nextLevel, false)
        local updatedData = getVehicleTuningData(veh)
        cb({ ok = true, tuning = updatedData })
        return
    end
    cb({ ok = false })
end)

-- Quick Tuning Toggle Callback (Turbo)
RegisterNUICallback('quickTuningToggle', function(data, cb)
    local toggle = tostring(data and data.toggle)
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if veh ~= 0 and DoesEntityExist(veh) then
        SetVehicleModKit(veh, 0)
        if toggle == 'turbo' then
            local currentState = IsToggleModOn(veh, 18)
            ToggleVehicleMod(veh, 18, not currentState)
            local updatedData = getVehicleTuningData(veh)
            cb({ ok = true, tuning = updatedData })
            return
        end
    end
    cb({ ok = false })
end)

-- Quick Tuning Colors Palette
local TUNING_COLORS = {
    { label = 'Negro', id = 0 },
    { label = 'Blanco', id = 111 },
    { label = 'Rojo', id = 27 },
    { label = 'Azul', id = 64 },
    { label = 'Verde', id = 50 },
    { label = 'Amarillo', id = 88 },
    { label = 'Naranja', id = 38 },
    { label = 'Púrpura', id = 145 },
    { label = 'Dorado', id = 158 },
    { label = 'Mate Negro', id = 12 },
    { label = 'Cromo', id = 120 }
}

RegisterNUICallback('quickTuningColor', function(data, cb)
    local target = tostring(data and data.target) -- 'primary' or 'secondary'
    local dir = tonumber(data and data.direction) or 1
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if veh ~= 0 and DoesEntityExist(veh) then
        local primary, secondary = GetVehicleColours(veh)
        local currentId = (target == 'primary') and primary or secondary

        local currentIdx = 1
        for idx, col in ipairs(TUNING_COLORS) do
            if col.id == currentId then currentIdx = idx break end
        end

        local nextIdx = currentIdx + dir
        if nextIdx > #TUNING_COLORS then nextIdx = 1 end
        if nextIdx < 1 then nextIdx = #TUNING_COLORS end

        local newColor = TUNING_COLORS[nextIdx]
        if target == 'primary' then
            SetVehicleColours(veh, newColor.id, secondary)
        else
            SetVehicleColours(veh, primary, newColor.id)
        end

        local updatedData = getVehicleTuningData(veh)
        cb({ ok = true, tuning = updatedData })
        return
    end
    cb({ ok = false })
end)

-- Quick Tuning Window Tint Callback
RegisterNUICallback('quickTuningTint', function(data, cb)
    local dir = tonumber(data and data.direction) or 1
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if veh ~= 0 and DoesEntityExist(veh) then
        local currentTint = GetVehicleWindowTint(veh)
        local nextTint = currentTint + dir
        if nextTint > 5 then nextTint = 0 end
        if nextTint < 0 then nextTint = 5 end

        SetVehicleWindowTint(veh, nextTint)
        local updatedData = getVehicleTuningData(veh)
        cb({ ok = true, tuning = updatedData })
        return
    end
    cb({ ok = false })
end)

-- Quick Tuning Extras Callback
RegisterNUICallback('quickTuningExtra', function(data, cb)
    local dir = tonumber(data and data.direction) or 1
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)

    if veh ~= 0 and DoesEntityExist(veh) then
        local available = {}
        for i = 1, 12 do
            if DoesExtraExist(veh, i) then
                table.insert(available, i)
            end
        end

        if #available > 0 then
            local currentExtraIdx = tonumber(data and data.extraIdx) or 1
            local nextIdx = currentExtraIdx + dir
            if nextIdx > #available then nextIdx = 1 end
            if nextIdx < 1 then nextIdx = #available end
            local extraId = available[nextIdx]

            local isTurnedOn = IsVehicleExtraTurnedOn(veh, extraId)
            SetVehicleExtra(veh, extraId, isTurnedOn and 1 or 0)

            local updatedData = getVehicleTuningData(veh)
            cb({ ok = true, tuning = updatedData, extraIdx = nextIdx })
            return
        end
    end
    cb({ ok = false })
end)

RegisterCommand('zyra_quickmenu', function()
    openQuickMenu()
end, false)
RegisterKeyMapping('zyra_quickmenu', 'Zyra Admin Quick Menu', 'keyboard', Config.QuickAccessMenuKey or 'F7')

RegisterCommand('zyra_qa_noclip', function()
    QBCore.Functions.TriggerCallback('zyra_adminpanel:server:canUseQuickAccess', function(ok)
        if ok then
            setNoclip(not noclipEnabled)
        end
    end)
end, false)

RegisterCommand('zyra_qa_invisibility', function()
    QBCore.Functions.TriggerCallback('zyra_adminpanel:server:canUseQuickAccess', function(ok)
        if ok then
            setInvisibility(not invisibilityEnabled)
        end
    end)
end, false)

RegisterCommand('zyra_qa_deletecar', function()
    QBCore.Functions.TriggerCallback('zyra_adminpanel:server:canUseQuickAccess', function(ok)
        if not ok then return end
        TriggerServerEvent('zyra_adminpanel:server:purgeVehicles')
        QBCore.Functions.Notify('Eliminando todos los vehículos del servidor...', 'info')
    end)
end, false)

CreateThread(function()
    Wait(1000)
    loadQuickBinds()
    applyQuickBinds()
end)


RegisterCommand("adminpanel", function()
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:canOpen", function(ok, msg)
        if ok then
            setNui(true, "login")
        else
            QBCore.Functions.Notify(msg or "No tienes permisos.", "error")
        end
    end)
end, false)

-- Optional: also allow opening via chat suggestion
TriggerEvent('chat:addSuggestion', '/adminpanel', 'Abrir el panel de administración (solo whitelist).')


-- Block all game controls while the NUI is open (only interact with the panel)
CreateThread(function()
    while true do
        if nuiOpen then
            DisableAllControlActions(0)
            EnableControlAction(0, 1, true)  -- LookLeftRight
            EnableControlAction(0, 2, true)  -- LookUpDown
            EnableControlAction(0, 32, true) -- W
            EnableControlAction(0, 33, true) -- S
            EnableControlAction(0, 34, true) -- A
            EnableControlAction(0, 35, true) -- D
            EnableControlAction(0, 44, true) -- Q
            EnableControlAction(0, 38, true) -- E
            EnableControlAction(0, 21, true) -- Shift
            EnableControlAction(0, 36, true) -- Ctrl
            EnableControlAction(0, 245, true) -- Chat
            -- NOTE: NUI mouse/keyboard input still works because focus is set.
            -- We intentionally keep game controls blocked so you can't move/shoot/etc.
            Wait(0)
        else
            Wait(1000)
        end
    end
end)

RegisterNUICallback("getBansData", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:getBansData", function(payload)
        cb(payload or { ok = false, bans = {}, count = 0 })
    end)
end)

RegisterNUICallback("removeBan", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:removeBan", function(ok, msg)
        cb({ ok = ok, message = msg })
    end, data)
end)

RegisterNetEvent('zyra_adminpanel:client:banResult', function(payload)
    SendNUIMessage({
        action = 'banResult',
        ok = payload and payload.ok == true,
        message = (payload and payload.message) or 'No se pudo crear el ban'
    })
end)

RegisterNUICallback("createBan", function(data, cb)
    QBCore.Functions.TriggerCallback('zyra_adminpanel:server:createBan', function(result)
        if type(result) ~= 'table' then
            cb({ ok = false, message = 'Respuesta inválida del servidor' })
            return
        end
        cb(result)
    end, data)
end)

RegisterNUICallback("getGroupsData", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:getGroupsData", function(payload)
        cb(payload)
    end)
end)

RegisterNUICallback("saveGroupsData", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminpanel:server:saveGroupsData", function(ok, msg)
        cb({ ok = ok, message = msg })
    end, data)
end)

-- ═══════════════════════════════════════════════════════════════
--  ANTI-CHEAT — datos para la vista + alerta en vivo al panel
-- ═══════════════════════════════════════════════════════════════
RegisterNUICallback("getLiveMap", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:getLiveMap", function(data)
        cb(data or { ok = false })
    end)
end)
RegisterNUICallback("getAntiCheatData", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:getAntiCheat", function(data)
        cb(data or { ok = false })
    end)
end)

-- El servidor (anticheat.lua) envía la alerta a los admins; la reenviamos al NUI
RegisterNetEvent('zyra_adminmenu:acAlert', function(info)
    SendNUIMessage({ action = 'acAlert', info = info })
end)

-- ═══════════════════════════════════════════════════════════════
--  ANTI-CHEAT — spawner de prueba (/actest) y notificaciones
-- ═══════════════════════════════════════════════════════════════
local function acNotify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

RegisterNetEvent('zyra_adminmenu:clientNotify', function(msg, t)
    acNotify(('~y~[Anti-Cheat]~s~ %s'):format(msg or ''))
end)

-- Spawner del comando /actest (prueba del escudo)
RegisterNetEvent('zyra_adminmenu:acTest', function(n)
    CreateThread(function()
        acNotify(('~o~Prueba del escudo:~s~ creando %d vehículos...'):format(n))
        local model = `blista`
        RequestModel(model)
        local t0 = GetGameTimer()
        while not HasModelLoaded(model) and GetGameTimer() - t0 < 5000 do Wait(10) end
        local base = GetEntityCoords(PlayerPedId())
        for i = 1, n do
            local ang = (i * 137) % 360 * 0.0174533
            local dist = 6.0 + math.floor(i / 8) * 4.0
            local x = base.x + math.cos(ang) * dist
            local y = base.y + math.sin(ang) * dist
            local veh = CreateVehicle(model, x, y, base.z + 0.5, 0.0, true, false)
            if veh and veh ~= 0 then SetVehicleOnGroundProperly(veh) end
            Wait(120)
        end
        SetModelAsNoLongerNeeded(model)
    end)
end)

-- ── Banco de pruebas /acprobe: cada vector reporta desde el cliente
--    para que 'source' sea correcto en el servidor ──
RegisterNetEvent('zyra_adminmenu:acProbeReport', function(payload)
    acNotify('~o~[Prueba]~s~ salud/armadura imposible')
    TriggerServerEvent('zyra_adminmenu:acProbeReportSelf', payload)
end)
RegisterNetEvent('zyra_adminmenu:acProbeBlink', function(dist)
    acNotify('~o~[Prueba]~s~ teleport/blink')
    TriggerServerEvent('zyra_adminmenu:acProbeBlinkSelf', dist)
end)
RegisterNetEvent('zyra_adminmenu:acProbeFlood', function(n)
    acNotify('~o~[Prueba]~s~ flood de eventos')
    -- Genera el flood real de ticks para pasar por la ruta legítima
    for _ = 1, (tonumber(n) or 100) do TriggerServerEvent('zyra_adminmenu:tick') end
    TriggerServerEvent('zyra_adminmenu:acProbeFloodSelf')
end)
RegisterNetEvent('zyra_adminmenu:acProbeWeapon', function()
    acNotify('~o~[Prueba]~s~ arma prohibida')
    TriggerServerEvent('zyra_adminmenu:acProbeWeaponSelf')
end)
RegisterNetEvent('zyra_adminmenu:acProbeExplosion', function()
    acNotify('~o~[Prueba]~s~ explosión ilegal')
    TriggerServerEvent('zyra_adminmenu:acProbeExplosionSelf')
end)
RegisterNetEvent('zyra_adminmenu:acProbeProtected', function(evName)
    acNotify('~o~[Prueba]~s~ evento protegido: ' .. tostring(evName))
    -- Dispara el evento protegido SIN ser el recurso autorizado → debe saltar
    TriggerServerEvent(evName)
end)

-- ═══════════════════════════════════════════════════════════════
--  ANTI-CHEAT — configuración (centro de ajustes del panel)
-- ═══════════════════════════════════════════════════════════════
RegisterNUICallback("acGetConfig", function(_, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acGetConfig", function(data)
        cb(data or { ok = false })
    end)
end)
RegisterNUICallback("acToggle", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acToggle", function(ok) cb(ok) end, data)
end)
RegisterNUICallback("acAction", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acAction", function(ok) cb(ok) end, data)
end)
RegisterNUICallback("acBulkToggle", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acBulkToggle", function(ok) cb(ok) end, data)
end)
RegisterNUICallback("acBulkAction", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acBulkAction", function(ok) cb(ok) end, data)
end)
RegisterNUICallback("acThreshold", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acThreshold", function(ok) cb(ok) end, data)
end)
RegisterNUICallback("acSetMaster", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acMaster", function(ok) cb(ok) end, data)
end)
RegisterNUICallback("acSaveList", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acList", function(ok) cb(ok) end, data)
end)
RegisterNUICallback("acSetting", function(data, cb)
    QBCore.Functions.TriggerCallback("zyra_adminmenu:server:acSetting", function(ok) cb(ok) end, data)
end)


-- Zyra Tracker: reporte local de muerte para mostrar calavera en el mapa admin.
-- Optimizado: solo envía si hay cambio real (resmon ~0.00 en idle).
CreateThread(function()
    local lastDead, lastHp, lastPlate, lastSend = nil, -999, '', 0
    while true do
        Wait(2500)
        local ped = PlayerPedId()
        if ped and ped ~= 0 then
            local hp = GetEntityHealth(ped) or 0
            local dead = IsEntityDead(ped) or IsPedDeadOrDying(ped, true) or (LocalPlayer and LocalPlayer.state and (LocalPlayer.state.isDead == true or LocalPlayer.state.dead == true)) or false
            local vehData = nil
            local plate = ''
            local veh = GetVehiclePedIsIn(ped, false)
            if veh and veh ~= 0 then
                local model = GetEntityModel(veh)
                local display = GetDisplayNameFromVehicleModel(model)
                local label = GetLabelText(display)
                if not label or label == 'NULL' then label = display end
                plate = (GetVehicleNumberPlateText(veh) or 'SIN PLACA'):gsub('^%s*(.-)%s*$', '%1')
                vehData = {
                    inVeh = true,
                    model = model,
                    modelName = display or 'UNKNOWN',
                    label = label or display or 'Vehículo',
                    plate = plate,
                    class = GetVehicleClass(veh) or 0,
                    engine = math.floor(GetVehicleEngineHealth(veh) or 0),
                    body = math.floor(GetVehicleBodyHealth(veh) or 0),
                    speed = math.floor((GetEntitySpeed(veh) or 0.0) * 3.6),
                    seat = -2
                }
                for seat=-1, 6 do
                    if GetPedInVehicleSeat(veh, seat) == ped then vehData.seat = seat break end
                end
            end
            local now = GetGameTimer()
            local changed = (dead ~= lastDead) or (math.abs(hp - lastHp) >= 8) or (plate ~= lastPlate) or ((now - lastSend) > 15000)
            if changed then
                lastDead, lastHp, lastPlate, lastSend = dead, hp, plate, now
                TriggerServerEvent('zyra_adminmenu:server:trackerStatus', { dead = dead == true, health = hp, vehicle = vehData })
            end
        end
    end
end)

-- ═══════════════════════════════════════════════════════════════
--  MULTI STREAM — captura de pantalla en vivo para admins
--  Requiere el recurso screenshot-basic iniciado para ver imagen real.
-- ═══════════════════════════════════════════════════════════════
RegisterNUICallback('multiStreamStart', function(data, cb)
    local id = tonumber(data and data.id)
    if id then TriggerServerEvent('zyra_adminpanel:server:multiStreamStart', id) end
    cb(true)
end)

RegisterNUICallback('multiStreamStop', function(data, cb)
    local id = tonumber(data and data.id)
    if id then TriggerServerEvent('zyra_adminpanel:server:multiStreamStop', id) end
    cb(true)
end)

RegisterNUICallback('multiStreamFrame', function(data, cb)
    local id = tonumber(data and data.id)
    local streams = tonumber(data and data.streams) or 1
    local profile = tostring(data and data.profile or 'stable')
    if id then TriggerServerEvent('zyra_adminpanel:server:multiStreamFrameRequest', id, streams, profile) end
    cb(true)
end)

local MultiStreamIncoming = {}

RegisterNetEvent('zyra_adminpanel:client:multiStreamCapture', function(adminSrc, streams, profile)
    adminSrc = tonumber(adminSrc)
    streams = tonumber(streams) or 1
    profile = tostring(profile or 'stable')
    if not adminSrc then return end

    if GetResourceState('screenshot-basic') ~= 'started' then
        TriggerServerEvent('zyra_adminpanel:server:multiStreamFrameResponse', adminSrc, nil, 'screenshot-basic no iniciado')
        return
    end

    -- Perfil FLUIDO anti-crash: menos resolución = paquetes mucho más pequeños,
    -- por eso permite más FPS sin Reliable network event size overflow.
    local quality = 0.18
    local maxWidth = 520
    local chunkDelay = 4
    local chunkSize = 7000
    local maxChunks = 70
    if streams <= 1 then
        quality = 0.20
        maxWidth = 560
        chunkDelay = 2
        chunkSize = 8000
        maxChunks = 75
    elseif streams <= 2 then
        quality = 0.18
        maxWidth = 500
        chunkDelay = 4
        chunkSize = 7000
        maxChunks = 65
    elseif streams >= 5 then
        quality = 0.14
        maxWidth = 400
        chunkDelay = 8
        chunkSize = 6000
        maxChunks = 55
    end

    exports['screenshot-basic']:requestScreenshot({
        encoding = 'jpg',
        quality = quality,
        maxWidth = maxWidth
    }, function(data)
        if not data or data == '' then
            TriggerServerEvent('zyra_adminpanel:server:multiStreamFrameResponse', adminSrc, nil, 'captura vacía')
            return
        end

        -- No mandamos el base64 entero en un evento porque FiveM puede fallar
        -- serializando paquetes grandes. Se divide en trozos pequeños y el
        -- cliente admin lo vuelve a montar antes de pasarlo al NUI.
        local captureId = tostring(GetGameTimer()) .. ':' .. tostring(math.random(100000, 999999))
        local total = math.ceil(#data / chunkSize)

        -- Protección extra: si la captura es demasiado pesada, no se envía.
        -- Evita Reliable network event size overflow y desconexiones del cliente.
        if total > maxChunks then
            TriggerServerEvent('zyra_adminpanel:server:multiStreamFrameResponse', adminSrc, nil, 'captura demasiado pesada, bajando calidad')
            return
        end

        for i = 1, total do
            local from = ((i - 1) * chunkSize) + 1
            local chunk = data:sub(from, from + chunkSize - 1)
            TriggerServerEvent('zyra_adminpanel:server:multiStreamFrameChunk', adminSrc, captureId, total, i, chunk)
            -- No mandar todos los trozos en el mismo tick. FiveM puede expulsar por overflow.
            Wait(chunkDelay)
        end
    end)
end)

RegisterNetEvent('zyra_adminpanel:client:multiStreamFrame', function(targetId, image, errorMsg)
    SendNUIMessage({
        action = 'multiStreamFrame',
        id = targetId,
        image = image,
        error = errorMsg
    })
end)

RegisterNetEvent('zyra_adminpanel:client:multiStreamFrameChunk', function(targetId, captureId, total, index, chunk)
    targetId = tonumber(targetId)
    total = tonumber(total)
    index = tonumber(index)
    if not targetId or not captureId or not total or not index or not chunk then return end
    if total < 1 or total > 90 or index < 1 or index > total then return end

    local key = tostring(targetId) .. ':' .. tostring(captureId)
    local pack = MultiStreamIncoming[key]
    if not pack then
        pack = { total = total, chunks = {}, received = 0, started = GetGameTimer() }
        MultiStreamIncoming[key] = pack
    end

    if not pack.chunks[index] then
        pack.chunks[index] = chunk
        pack.received = pack.received + 1
    end

    if pack.received >= pack.total then
        local image = table.concat(pack.chunks, '')
        MultiStreamIncoming[key] = nil
        SendNUIMessage({
            action = 'multiStreamFrame',
            id = targetId,
            image = image,
            error = nil
        })
    end
end)

CreateThread(function()
    while true do
        Wait(10000)
        local now = GetGameTimer()
        for key, pack in pairs(MultiStreamIncoming) do
            if pack.started and (now - pack.started) > 15000 then
                MultiStreamIncoming[key] = nil
            end
        end
    end
end)

function GetEntityInCrosshair()
    local camCoords = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local pitch = math.rad(rot.x)
    local yaw = math.rad(rot.z)
    local forward = vector3(-math.sin(yaw) * math.abs(math.cos(pitch)), math.cos(yaw) * math.abs(math.cos(pitch)), math.sin(pitch))
    local farCoords = camCoords + (forward * 150.0)
    local rayHandle = StartExpensiveSynchronousShapeTestLosProbe(camCoords.x, camCoords.y, camCoords.z, farCoords.x, farCoords.y, farCoords.z, -1, PlayerPedId(), 0)
    local _, hit, _, _, entityHit = GetShapeTestResult(rayHandle)
    if hit == 1 and DoesEntityExist(entityHit) then
        return entityHit
    end
    return nil
end
