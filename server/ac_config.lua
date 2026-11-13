-- ═══════════════════════════════════════════════════════════════
--  SERVER | Estado y persistencia de la config del anti-cheat
--  Guarda en data/anticheat.json. Fusiona con los defaults del
--  catálogo. Expone ZyraAC_IsEnabled / ZyraAC_ActionFor y los
--  callbacks para la UI del panel.
-- ═══════════════════════════════════════════════════════════════

local AC_FILE = 'data/anticheat.json'
local ACState = { detections = {}, thresholds = {}, actions = {}, settings = {}, lists = {} }

-- ── Cargar defaults del catálogo ───────────────────────────────
local function buildDefaults()
    local d = { detections = {}, thresholds = {}, actions = {}, settings = {}, lists = {
        protectedEvents = {}, blacklistEvents = {}, whitelistEvents = {},
        banEvents = {}, protectedResources = {},
        -- Listas de la extensión UI
        whitelistModels = {}, blockedModels = {}, weaponBlacklist = {},
        explBlocked = { 2, 3, 4, 5, 25, 32, 33, 35 }, explAllowed = {},
        -- Anti-Dump (extras que añada el admin; los built-in van en el catálogo)
        dumperResources = {}, dumperEvents = {},
    } }
    for _, det in ipairs(ZyraAC.Detections) do
        d.detections[det.key] = det.default
        d.actions[det.key] = det.action
    end
    for _, t in ipairs(ZyraAC.Thresholds) do
        d.thresholds[t.key] = t.default
    end
    -- ── Escalares de la extensión UI → settings ────────────────
    for _, w in ipairs(ZyraAC.WeaponDetections or {}) do
        d.settings['weap_' .. w.key] = w.default
    end
    for _, l in ipairs(ZyraAC.LogCategories or {}) do
        d.settings['log_' .. l.key] = true
    end
    for _, g in ipairs(ZyraAC.GeneralDefs or {}) do
        d.settings[g.key] = g.default
    end
    if ZyraAC.SpawnDefs then
        local s = ZyraAC.SpawnDefs
        for _, lim in ipairs(s.limits) do
            d.settings[lim.maxKey] = lim.maxDef
            d.settings[lim.winKey] = lim.winDef
        end
        d.settings[s.recallKey] = s.recallDef
        d.settings[s.actionKey] = s.actionDef
        d.settings[s.strictKey] = s.strictDef
        d.settings[s.warnKey]   = s.warnDef
    end
    return d
end

-- ── Cargar del archivo (o defaults) ────────────────────────────
local function loadState()
    ACState = buildDefaults()
    local raw = LoadResourceFile(GetCurrentResourceName(), AC_FILE)
    if raw and raw ~= '' then
        local ok, saved = pcall(json.decode, raw)
        if ok and type(saved) == 'table' then
            -- Fusionar lo guardado sobre los defaults (respeta claves nuevas)
            for k, v in pairs(saved.detections or {}) do ACState.detections[k] = v end
            for k, v in pairs(saved.thresholds or {}) do ACState.thresholds[k] = v end
            for k, v in pairs(saved.actions or {}) do ACState.actions[k] = v end
            for k, v in pairs(saved.settings or {}) do ACState.settings[k] = v end
            if saved.lists then
                for k, v in pairs(saved.lists) do ACState.lists[k] = v end
            end
        end
    end
end

local function saveState()
    SaveResourceFile(GetCurrentResourceName(), AC_FILE, json.encode(ACState), -1)
end

CreateThread(function()
    Wait(500)
    loadState()
    if ACState.settings and ACState.settings.masterEnabled ~= nil then
        Config.UseZyraAnticheat = ACState.settings.masterEnabled == true
    end
    -- print('[zyra_adminmenu] ^2Config del anti-cheat cargada^0')
end)

-- ── API para que anticheat.lua consulte el estado ──────────────
function ZyraAC_IsEnabled(key)
    if Config.UseZyraAnticheat == false then return false end
    local v = ACState.detections[key]
    if v == nil then return false end
    return v == true
end

function ZyraAC_Setting(key)
    return ACState.settings[key]
end

function ZyraAC_ActionFor(key)
    return ACState.actions[key] or 'log'
end

function ZyraAC_Threshold(key)
    return ACState.thresholds[key]
end

function ZyraAC_List(key)
    return ACState.lists[key] or {}
end

-- ── Permisos: solo quien pueda administrar el panel ────────────
local function acCanManage(src)
    if _G.ZyraPanel_IsAllowed then
        for _, id in ipairs(GetPlayerIdentifiers(src) or {}) do
            if id:sub(1, 8) == 'license:' and _G.ZyraPanel_IsAllowed(id) then return true end
        end
    end
    return false
end

-- ── Callbacks del panel ────────────────────────────────────────
local QBCoreAC = QBCore
if QBCoreAC then
    -- Leer catálogo + estado actual (para pintar la UI)
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acGetConfig', function(source, cb)
        if not acCanManage(source) then cb({ ok = false }) return end
        cb({
            ok = true,
            master = Config.UseZyraAnticheat ~= false,
            categories = ZyraAC.Categories,
            statusLabels = ZyraAC.StatusLabels,
            detections = ZyraAC.Detections,
            thresholdsDef = ZyraAC.Thresholds,
            actions = ZyraAC.Actions,
            actionLabels = ZyraAC.ActionLabels,
            -- Extensión UI (Spawns / Armas / Logs / General)
            weaponDefs = ZyraAC.WeaponDetections,
            explosionTypes = ZyraAC.ExplosionTypes,
            logDefs = ZyraAC.LogCategories,
            spawnDefs = ZyraAC.SpawnDefs,
            generalDefs = ZyraAC.GeneralDefs,
            generalGroups = ZyraAC.GeneralGroups,
            state = ACState,
        })
    end)

    -- Guardar un toggle de detección
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acToggle', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        if data and data.key ~= nil then
            ACState.detections[data.key] = data.value == true
            saveState()
            cb(true)
        else cb(false) end
    end)

    -- Guardar la acción de una detección
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acAction', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        if data and data.key and data.action then
            ACState.actions[data.key] = data.action
            saveState()
            cb(true)
        else cb(false) end
    end)

    -- Guardar un umbral
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acThreshold', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        if data and data.key then
            ACState.thresholds[data.key] = tonumber(data.value) or ACState.thresholds[data.key]
            saveState()
            cb(true)
        else cb(false) end
    end)

    -- Guardar el interruptor maestro (runtime + persistido)
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acMaster', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        Config.UseZyraAnticheat = data.value == true
        ACState.settings = ACState.settings or {}
        ACState.settings.masterEnabled = data.value == true
        saveState()
        cb(true)
    end)

    -- Bulk: activar/desactivar todas las detecciones
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acBulkToggle', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        local value = data and data.value == true
        for _, det in ipairs(ZyraAC.Detections or {}) do
            ACState.detections[det.key] = value
        end
        saveState()
        cb(true)
    end)

    -- Bulk: misma acción para todas las detecciones
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acBulkAction', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        local action = data and data.action
        local allowed = { ban = true, kick = true, log = true, alert = true }
        if not action or not allowed[action] then cb(false) return end
        for _, det in ipairs(ZyraAC.Detections or {}) do
            ACState.actions[det.key] = action
        end
        saveState()
        cb(true)
    end)

    -- Guardar listas (protectedEvents, blacklist, whitelist, banEvents, resources)
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acList', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        if data and data.key and type(data.items) == 'table' then
            ACState.lists[data.key] = data.items
            saveState()
            cb(true)
        else cb(false) end
    end)

    -- Guardar un ajuste escalar (bool/number/text) de la extensión UI
    QBCoreAC.Functions.CreateCallback('zyra_adminmenu:server:acSetting', function(source, cb, data)
        if not acCanManage(source) then cb(false) return end
        if data and data.key ~= nil then
            ACState.settings[data.key] = data.value
            saveState()
            cb(true)
        else cb(false) end
    end)
end
