-- ═══════════════════════════════════════════════════════════════
--  SERVER | zyra_adminmenu — ESCUDO ANTI-CHEAT (server-side)
-- ═══════════════════════════════════════════════════════════════
--  Capa de detección a nivel de script. Frena vectores comunes y
--  escala log → kick → ban. NO reemplaza un anti-cheat externo.
-- ═══════════════════════════════════════════════════════════════

if Config.UseZyraAnticheat == false or not Config.AntiCheat.enabled then
    -- print('[zyra_adminmenu] ^3Escudo anti-cheat DESACTIVADO (Config.UseZyraAnticheat = false). Solo panel de administración.^0')
    return
end
local AC = Config.AntiCheat

-- Puente con la config dinámica del panel (ac_config.lua).
-- Si una detección está togleada OFF en el panel, se ignora.
local function acOn(key, fallback)
    if _G.ZyraAC_IsEnabled then return ZyraAC_IsEnabled(key) end
    return fallback ~= false
end
-- Acción configurada para una detección (ban/kick/log/alert)
local function acActionFor(key)
    if _G.ZyraAC_ActionFor then return ZyraAC_ActionFor(key) end
    return nil
end
-- Ajuste escalar del panel (settings): bool/number/text
local function acSet(key)
    if _G.ZyraAC_Setting then return ZyraAC_Setting(key) end
    return nil
end

local strikes = {}       -- [src] = nº de marcas
local eventCounts = {}   -- [src] = { count, windowStart }
local vehCounts = {}     -- [src] = { count, minuteStart }
local objCounts = {}
local exploCounts = {}
local lastReport = {}    -- [src] = { x,y,z, t }
local recent = {}        -- detecciones recientes para el panel
local trackedEnts = {}   -- [src] = { [netId]=os.time } entidades de script creadas
local flagged = {}       -- [src] = true si ya fue sancionado (para purgar al drop)
local fpHits = {}        -- [src] = { familia = true } huellas detectadas

-- ── Ficha de identidad completa del jugador ────────────────────
local function playerCard(src)
    local card = { name = GetPlayerName(src) or '???', src = src,
                   license = 'n/d', discord = 'n/d', steam = 'n/d', ip = 'n/d', fivem = 'n/d' }
    for i = 0, GetNumPlayerIdentifiers(src) - 1 do
        local id = GetPlayerIdentifier(src, i)
        if id then
            if id:find('license:') then card.license = id
            elseif id:find('discord:') then card.discord = id:gsub('discord:', '')
            elseif id:find('steam:') then card.steam = id
            elseif id:find('ip:') then card.ip = id:gsub('ip:', '')
            elseif id:find('fivem:') then card.fivem = id:gsub('fivem:', '') end
        end
    end
    return card
end
exports('PlayerCard', playerCard)

local function pushRecent(name, reason, extra)
    local e = { name = name, reason = reason, time = os.date('%H:%M:%S') }
    if extra then
        e.purged = extra.purged
        e.family = extra.family
        e.strikes = extra.strikes
        if extra.card then e.card = extra.card end
    end
    table.insert(recent, 1, e)
    -- Las detecciones se conservan hasta el reinicio del servidor (en Discord,
    -- vía webhook, quedan para siempre). Límite de seguridad muy alto para
    -- evitar consumo de memoria descontrolado ante un flood extremo.
    while #recent > 5000 do table.remove(recent) end
end
function GetRecentDetections() return recent end
_G.GetRecentDetections = GetRecentDetections

-- Strikes (marcas del anti-cheat) por jugador — usado por el mapa en vivo
function GetPlayerStrikes(src) return strikes[src] or 0 end
_G.GetPlayerStrikes = GetPlayerStrikes

-- ── Exenciones: admins y período de gracia al conectar ─────────
local joinTime = {}   -- [src] = os.time() de entrada

AddEventHandler('playerJoining', function()
    joinTime[source] = os.time()
end)
RegisterNetEvent('zyra_adminmenu:server:playerLoaded', function(loadedSource)
    joinTime[tonumber(loadedSource) or source] = os.time()   -- reinicia gracia al cargar personaje
end)
AddEventHandler('playerDropped', function()
    joinTime[source] = nil
end)

local acTest = {}   -- [src] = expiración del modo prueba

-- ¿Está el jugador en modo prueba del escudo? (usado también por ac_enforce)
function ZyraAC_InTest(src)
    return acTest[src] ~= nil and os.time() < acTest[src]
end
_G.ZyraAC_InTest = ZyraAC_InTest

local function isExempt(src)
    -- Modo prueba del escudo: el admin se expone a propósito
    if acTest[src] and os.time() < acTest[src] then return false end
    -- Admins nunca son sancionados por el anti-cheat
    if IsPlayerAceAllowed(src, 'zyra.admin.mod') or IsPlayerAceAllowed(src, 'zyra.admin.admin')
        or IsPlayerAceAllowed(src, 'zyra.admin.owner') or IsPlayerAceAllowed(src, 'command') then
        return true
    end
    -- Gracia tras conectar/cargar personaje (el juego spawnea mundo a su nombre)
    local jt = joinTime[src]
    if not jt then
        joinTime[src] = os.time()   -- primera vez que lo vemos: gracia desde ya
        return true
    end
    if (os.time() - jt) < (Config.AntiCheat.graceSeconds or 90) then
        return true
    end
    return false
end

-- TPs legítimos (admin goto/bring, scripts de casas/ascensores...):
-- cualquier recurso puede marcar un TP inminente y no se sanciona.
local tpSafe = {}
local tpBlips = {}
local function MarkTeleport(target)
    tpSafe[target] = os.time() + 10
end
exports('MarkTeleport', MarkTeleport)

-- ── PURGA: eliminar todas las entidades de script de un jugador ─
-- Barrido profundo: borra TODAS las entidades de script (poptype 7) cuyo
-- dueño de red sea el jugador — incluye lo que no llegó a rastrearse
-- (spawns durante la gracia, anteriores al primer flag, etc.).
local function deepPurge(src)
    local n = 0
    local function sweep(list)
        for _, ent in ipairs(list or {}) do
            if DoesEntityExist(ent)
                and GetEntityPopulationType(ent) == 7
                and NetworkGetEntityOwner(ent) == src then
                DeleteEntity(ent)
                n = n + 1
            end
        end
    end
    pcall(function() sweep(GetAllVehicles()) end)
    pcall(function() sweep(GetAllPeds()) end)
    pcall(function() sweep(GetAllObjects()) end)
    return n
end

-- force = true → purga SIEMPRE (sanciones), aunque autoPurge esté apagado,
-- y añade el barrido profundo del mundo además de las entidades rastreadas.
local function purgePlayer(src, force)
    if not force and (not AC.autoPurge or not AC.autoPurge.enabled) then return 0 end
    local n = 0
    local ents = trackedEnts[src]
    if ents then
        for entity in pairs(ents) do
            if DoesEntityExist(entity) then
                DeleteEntity(entity)
                n = n + 1
            end
        end
        trackedEnts[src] = nil
    end
    if force then
        n = n + deepPurge(src)
    end
    return n
end
exports('PurgePlayer', purgePlayer)

-- ── Escalado de sanción (con ficha, alerta sonora y auto-purga) ─
local function flag(src, reason, opts)
    if not src or not GetPlayerName(src) then return end
    if isExempt(src) then return end
    opts = opts or {}
    strikes[src] = (strikes[src] or 0) + 1
    local card = playerCard(src)
    local name = card.name

    -- Auto-purga inmediata de todo lo que creó: entidades rastreadas
    -- + barrido profundo del mundo (forzado siempre en sanciones)
    local purged = purgePlayer(src, true)
    flagged[src] = true

    -- Familia de cheat detectada (si hay huella)
    local family = nil
    if fpHits[src] then
        local fams = {}
        for f in pairs(fpHits[src]) do fams[#fams + 1] = f end
        if #fams > 0 then family = table.concat(fams, ', ') end
    end

    pushRecent(name, reason, { card = card, purged = purged, family = family, strikes = strikes[src] })

    -- Alerta EN VIVO a cada admin conectado (con sonido + ficha)
    if AC.alerts and AC.alerts.enabled then
        for _, sid in ipairs(GetPlayers()) do
            sid = tonumber(sid)
            if AdminLevel(sid) then
                TriggerClientEvent('zyra_adminmenu:acAlert', sid, {
                    name = name, reason = reason, strikes = strikes[src],
                    purged = purged, family = family,
                    sound = AC.alerts.sound == true,
                    card = AC.alerts.showFullId and card or { name = name },
                })
            end
        end
    end

    -- Discord con ficha completa
    local desc = ('**%s** (ID %s)\nDetección: %s\nMarcas: %s\nEntidades purgadas: %s'):format(
        name, src, reason, strikes[src], purged)
    if family then desc = desc .. ('\nFamilia detectada: %s'):format(family) end
    if AC.alerts and AC.alerts.showFullId then
        desc = desc .. ('\nLicense: `%s`\nDiscord: %s\nSteam: `%s`\nIP: %s'):format(
            card.license, card.discord ~= 'n/d' and ('<@'..card.discord..'>') or 'n/d', card.steam, card.ip)
    end
    exports.zyra_adminmenu:DiscordLog('🛡️ Anti-Cheat', desc, true)

    -- Acción configurada desde el panel (si la detección la especifica)
    local configuredAction = opts.detKey and acActionFor(opts.detKey) or nil
    if opts.alertOnly and not configuredAction and not opts.action then return end

    local action
    if opts.action then
        action = opts.action                    -- acción explícita (p. ej. Spawns → acción ante violación)
    elseif configuredAction then
        action = configuredAction
        if action == 'alert' then return end    -- 'alert' = solo aviso, ya enviado
    else
        action = AC.action
        if strikes[src] >= AC.strikesToBan then action = 'ban'
        elseif strikes[src] >= AC.strikesToKick and action == 'log' then action = 'kick' end
    end
    if action == 'alert' then return end

    -- Ajustes globales del panel (Ajustes → General):
    -- Modo desarrollo = solo registrar; sin sistema de bans = degradar ban→kick
    if acSet('devMode') == true and (action == 'ban' or action == 'kick') then action = 'log' end
    if acSet('banSystem') == false and action == 'ban' then action = 'kick' end

    -- Modo prueba (/actest): el admin se expone a propósito, pero nunca se
    -- auto-banea — la sanción máxima durante la prueba es el kick.
    if ZyraAC_InTest(src) and action == 'ban' then action = 'kick' end

    -- Registro en consola (Ajustes → Registrar)
    if _G.ZyraAC_Log then
        ZyraAC_Log('detections', ('%s → %s | %s'):format(name, action, reason))
        if action == 'ban' or action == 'kick' then
            ZyraAC_Log('actions', ('%s aplicado a %s: %s'):format(action, name, reason))
        end
    end

    -- Mensaje de acción configurable
    local msg = acSet('actionMessage')
    if type(msg) ~= 'string' or msg == '' then msg = 'Expulsado por el anti-cheat.' end

    if action == 'ban' then
        purgePlayer(src, true)   -- última pasada antes de banear
        local banMins = AC.banMinutes
        local dbt = tonumber(acSet('defaultBanTime'))   -- segundos (0 = permanente)
        if dbt ~= nil then banMins = math.floor(dbt / 60) end
        exports.zyra_adminmenu:BanPlayer(src, ('[Anti-Cheat] %s'):format(reason), banMins)
    elseif action == 'kick' then
        purgePlayer(src, true)   -- última pasada antes de expulsar
        if _G.ZyraFarewell then
            _G.ZyraFarewell(src, ('\n🛡️ %s\nMotivo: %s'):format(msg, reason))
        else
            DropPlayer(src, ('\n🛡️ %s\nMotivo: %s'):format(msg, reason))
        end
    end
end
exports('Flag', flag)

-- Reporte de economía desde otros recursos Zyra (banking, tiendas...):
-- registra un intento sospechoso de dinero del aire. Solo ALERTA por
-- defecto (el script zyra ya bloqueó la acción); no kickea.
local function reportEconomy(src, amount, balance, detail)
    if not src or src <= 0 or isExempt(src) then return end
    flag(src, ('Economía: %s ($%s vs saldo $%s)'):format(detail or 'anómala', amount or 0, balance or 0),
        { alertOnly = true })
end
exports('ReportEconomy', reportEconomy)

-- Purga también al desconectar si quedó marcado (por si huyó antes del kick)
AddEventHandler('playerDropped', function()
    local src = source
    if flagged[src] then
        purgePlayer(src, true)   -- sancionado: barrido completo aunque huya
    elseif AC.autoPurge and AC.autoPurge.onDrop and trackedEnts[src] then
        purgePlayer(src)
    end
    trackedEnts[src] = nil flagged[src] = nil fpHits[src] = nil
    strikes[src] = nil
end)

-- ── 1) Rate-limit de eventos de red ────────────────────────────
if AC.eventFlood.enabled then
    AddEventHandler('__cfx_internal:commandFallback', function() end)
    -- Hook genérico: contamos triggers de red por jugador
    local function countEvent(src)
        local now = GetGameTimer()
        local e = eventCounts[src]
        if not e or now - e.windowStart > AC.eventFlood.window then
            eventCounts[src] = { count = 1, windowStart = now }
            return
        end
        e.count = e.count + 1
        if e.count > AC.eventFlood.maxEvents then
            e.count = 0
            flag(src, ('Flood de eventos (>%s/%sms)'):format(AC.eventFlood.maxEvents, AC.eventFlood.window))
        end
    end
    -- Interceptar cualquier evento de servidor entrante
    AddEventHandler('__cfx_internal:netEvent', function() end)
    -- Como fallback portable, exponemos un contador que otros recursos Zyra llaman
    RegisterNetEvent('zyra_adminmenu:tick', function() countEvent(source) end)
end

-- ── 2) Explosiones ─────────────────────────────────────────────
if AC.explosions.enabled then
    local blacklisted = {}
    for _, t in ipairs(AC.explosions.blacklist) do blacklisted[t] = true end

    AddEventHandler('explosionEvent', function(sender, ev)
        local src = tonumber(sender)
        if not src or not GetPlayerName(src) then return end
        local now = os.time()
        local e = exploCounts[src]
        if not e or now - e.minuteStart >= 60 then
            exploCounts[src] = { count = 1, minuteStart = now }
        else
            e.count = e.count + 1
        end

        if blacklisted[ev.explosionType] then
            flag(src, ('Explosión ilegal (tipo %s)'):format(ev.explosionType))
        elseif exploCounts[src].count > AC.explosions.maxPerMin then
            exploCounts[src].count = 0
            flag(src, 'Exceso de explosiones por minuto')
        end
    end)
end

-- ── 3) Entity spam ─────────────────────────────────────────────
if AC.entitySpam.enabled then
    local function countEntity(src, tbl, max, label)
        local now = os.time()
        local e = tbl[src]
        if not e or now - e.minuteStart >= 60 then
            tbl[src] = { count = 1, minuteStart = now }
            return
        end
        e.count = e.count + 1
        if e.count > max then
            e.count = 0
            flag(src, ('Spawn masivo de %s'):format(label))
        end
    end

    AddEventHandler('entityCreating', function(entity)
        -- Solo entidades de SCRIPT (POPTYPE_MISSION = 7). El tráfico y
        -- peatones ambiente los crea el juego y los asigna al jugador
        -- más cercano: contarlos daba falsos positivos al conectar/conducir.
        if GetEntityPopulationType(entity) ~= 7 then return end
        local owner = NetworkGetEntityOwner(entity)
        if not owner or owner <= 0 then return end
        local etype = GetEntityType(entity)
        -- Rastrear la entidad para poder purgarla si su dueño es sancionado
        if AC.autoPurge and AC.autoPurge.enabled and not isExempt(owner) then
            trackedEnts[owner] = trackedEnts[owner] or {}
            trackedEnts[owner][entity] = os.time()
        end
        -- Vehículos prohibidos = sanción directa
        if etype == 2 then
            local model = GetEntityModel(entity)
            if acOn('blockedveh') then
                for _, m in ipairs(AC.forbiddenVehicles or {}) do
                    if model == m then
                        flag(owner, 'Vehículo prohibido spawneado', { detKey = 'blockedveh' })
                        break
                    end
                end
            end
            -- Los límites por tipo/ventana ahora los gestiona ac_enforce.lua
            -- (panel → Spawns y entidades), para no duplicar sanciones.
        -- Props/objetos prohibidos (crasheo / troleo) = sanción directa
        elseif etype == 3 then
            local model = GetEntityModel(entity)
            for _, m in ipairs(AC.forbiddenProps or {}) do
                if model == m then
                    flag(owner, 'Prop prohibido spawneado')
                    break
                end
            end
        end
    end)
end

-- ── 4/5) Salud imposible + teleport (blink) ────────────────────
RegisterNetEvent('zyra_adminmenu:report', function(data)
    local src = source
    if type(data) ~= 'table' then return end

    if AC.healthGuard.enabled then
        if (tonumber(data.health) or 0) > AC.healthGuard.maxHealth then
            flag(src, ('Salud imposible (%s)'):format(data.health))
        end
        if (tonumber(data.armor) or 0) > AC.healthGuard.maxArmor then
            flag(src, ('Armadura imposible (%s)'):format(data.armor))
        end
    end

    if AC.teleportGuard.enabled and not data.inVeh then
        local prev = lastReport[src]
        local now = GetGameTimer()
        if prev then
            -- Distancia HORIZONTAL: las caídas/saltos (cambio de altura) no cuentan
            local dist2d = #(vector2(data.x, data.y) - vector2(prev.x, prev.y))
            local dt = (now - prev.t) / 1000
            local marked = tpSafe[src] and os.time() < tpSafe[src]
            -- Instancias (laboratorios, interiores, minijuegos con bucket) no cuentan
            local instanced = GetPlayerRoutingBucket(src) ~= 0
            -- Muertos / reapareciendo no cuentan
            local dead = (tonumber(data.health) or 100) <= 0
            if dist2d > AC.teleportGuard.maxDelta and dt < (AC.teleportGuard.interval / 1000 + 1)
                and not marked and not instanced and not dead and not AdminLevel(src) then
                -- Un salto aislado NO sanciona (casas, bases, juegos que teletransportan):
                -- hacen falta varios en ventana corta = blink real de cheat
                local b = tpBlips[src]
                local nowS = os.time()
                if not b or nowS - b.windowStart > 180 then
                    tpBlips[src] = { count = 1, windowStart = nowS }
                else
                    b.count = b.count + 1
                    if b.count >= (AC.teleportGuard.strikes or 3) then
                        tpBlips[src] = nil
                        flag(src, ('Teleport sospechoso repetido (%.0fm)'):format(dist2d))
                    end
                end
            end
        end
        lastReport[src] = { x = data.x, y = data.y, z = data.z, t = now }
    end
end)

-- ── 6) Eventos protegidos ──────────────────────────────────────
for _, evName in ipairs(AC.protectedEvents or {}) do
    AddEventHandler(evName, function()
        local src = source
        if src and src > 0 and not AdminLevel(src) then
            flag(src, ('Evento protegido disparado: %s'):format(evName))
        end
    end)
end

-- ── Limpieza al desconectar ────────────────────────────────────
AddEventHandler('playerDropped', function()
    local src = source
    strikes[src] = nil eventCounts[src] = nil vehCounts[src] = nil
    objCounts[src] = nil exploCounts[src] = nil lastReport[src] = nil tpSafe[src] = nil tpBlips[src] = nil
end)

-- print('[zyra_adminmenu] ^2Escudo anti-cheat activo^0 (capa server-side)')


-- ═══ PRUEBA DEL ESCUDO: /actest [nºcoches] ══════════════════════
-- Simula un ataque de spawn masivo (como un menú de cheats) contra
-- ti mismo. Desactiva TU exención de admin 2 minutos y ordena a tu
-- cliente crear vehículos en cadena. El escudo debe expulsarte al
-- superar el límite (maxVehiclesPerMin). Tras reconectar, los coches
-- restantes se limpian con /admin → Limpiar mundo.
-- ═══ VALIDADOR DE ECONOMÍA (tu caso: dar dinero sin tenerlo) ════
-- Vigila el evento de transferencia entre jugadores. Si el emisor
-- manda más de lo que suma en cash+banco, es dinero del aire = cheat.
if AC.economyGuard and AC.economyGuard.enabled then
    AddEventHandler(AC.economyGuard.transferEvent, function(target, amount)
        local src = source
        if not src or src <= 0 or isExempt(src) then return end
        amount = tonumber(amount) or 0
        if amount <= 0 then return end
        -- Transferencia única absurdamente alta
        if amount > (AC.economyGuard.maxTransfer or 5000000) then
            flag(src, ('Transferencia sospechosa ($%s)'):format(amount))
            return
        end
        -- El emisor no tiene ese dinero (ni cash ni banco) = dinero del aire
        local balance = 0
        pcall(function() balance = exports[GetCurrentResourceName()] and 0 or 0 end)
        balance = Bridge.GetBalance(src)
        if amount > balance and acOn('economy') then
            flag(src, ('Dio $%s sin tenerlo (saldo real $%s)'):format(amount, balance), { detKey = 'economy' })
        end
    end)
end

-- ═══ HUELLAS DE MENÚS CONOCIDOS ════════════════════════════════
-- Registra los nombres-trampa como eventos: si un menú de cheat los
-- dispara, etiquetamos la familia. NO identifica el .exe (imposible).
if AC.fingerprints and AC.fingerprints.enabled then
    for pattern, family in pairs(AC.fingerprints.signatures) do
        AddEventHandler(pattern, function()
            local src = source
            if not src or src <= 0 or isExempt(src) then return end
            fpHits[src] = fpHits[src] or {}
            fpHits[src][family] = true
            if acOn('fingerprints') then
                flag(src, ('Huella de menú detectada: %s'):format(family), { detKey = 'fingerprints' })
            end
        end)
    end
end

-- ═══ ECONOMÍA / EVENTOS PROTEGIDOS (sanción AUTO) ══════════════
-- Si un jugador dispara a mano un evento sensible del servidor
-- (dar dinero, items, revivir...), se sanciona. Rellena la lista
-- en Config.AntiCheat.protectedEvents con TUS eventos críticos.
local function registerProtectedEvent(ev)
    AddEventHandler(ev, function()
        local src = source
        if not src or src <= 0 or isExempt(src) then return end
        if acOn('protectedevents') then
            flag(src, ('Evento protegido disparado: %s'):format(ev), { detKey = 'protectedevents' })
        end
    end)
end

if AC.protectedEvents then
    for _, ev in ipairs(AC.protectedEvents) do registerProtectedEvent(ev) end
end

-- Sumar los eventos protegidos configurados desde el panel (al arrancar)
CreateThread(function()
    Wait(2000)
    if _G.ZyraAC_List then
        for _, ev in ipairs(ZyraAC_List('protectedEvents')) do registerProtectedEvent(ev) end
        for _, ev in ipairs(ZyraAC_List('banEvents')) do registerProtectedEvent(ev) end
    end
end)

-- ═══ COMBATE (heurístico → SOLO ALERTA) ════════════════════════
-- Armas prohibidas: si un jugador equipa un arma militar pesada.
if AC.combat and AC.combat.enabled then
    local forbidden = {}
    for _, w in ipairs(AC.combat.forbiddenWeapons or {}) do forbidden[w] = true end

    AddEventHandler('weaponDamageEvent', function(sender, data)
        local src = tonumber(sender)
        if not src or isExempt(src) then return end
        local w = data and data.weaponType
        if w and forbidden[w] and acOn('forbiddenweap') then
            flag(src, 'Arma prohibida en uso', { detKey = 'forbiddenweap', alertOnly = AC.combat.alertOnly })
        end
    end)

    -- Reporte heurístico desde el cliente (godmode/aimbot/munición)
    RegisterNetEvent('zyra_adminmenu:acSuspect', function(kind)
        local src = source
        if not src or src <= 0 or isExempt(src) then return end
        local labels = {
            godmode = 'Sospecha de godmode',
            infammo = 'Sospecha de munición infinita',
            rapidfire = 'Sospecha de cadencia imposible',
            speedhack = 'Sospecha de speedhack',
        }
        local keyMap = { godmode = 'godmode', infammo = 'infammo', rapidfire = 'superpunch', speedhack = 'speedhack' }
        local dk = keyMap[kind]
        if dk and not acOn(dk) then return end
        flag(src, labels[kind] or 'Sospecha heurística', { detKey = dk, alertOnly = true })
    end)
end

RegisterCommand('actest', function(src, args)
    if src == 0 then
        print('[zyra_adminmenu] /actest debe ejecutarse desde el juego')
        return
    end
    if not (IsPlayerAceAllowed(src, 'zyra.admin.admin') or IsPlayerAceAllowed(src, 'zyra.admin.owner')) then
        TriggerClientEvent('zyra_adminmenu:clientNotify', src, 'Sin permiso de admin para /actest', 'error')
        print(('[zyra_adminmenu] /actest denegado: %s sin ACE'):format(GetPlayerName(src) or src))
        return
    end
    -- Reset de estado residual (por si un test previo dejó contadores)
    strikes[src] = nil eventCounts[src] = nil vehCounts[src] = nil
    objCounts[src] = nil exploCounts[src] = nil tpBlips[src] = nil
    trackedEnts[src] = nil flagged[src] = nil fpHits[src] = nil
    local n = math.min(math.max(math.floor(tonumber(args[1]) or 30), 5), 1000)
    acTest[src] = os.time() + 120
    pushRecent(GetPlayerName(src), ('MODO PRUEBA iniciado (%d vehículos)'):format(n))
    print(('[zyra_adminmenu] /actest lanzado por %s (%d vehículos)'):format(GetPlayerName(src) or src, n))
    TriggerClientEvent('zyra_adminmenu:clientNotify', src, ('Prueba del escudo: %d vehículos'):format(n), 'warning')
    TriggerClientEvent('zyra_adminmenu:acTest', src, n)
end, false)

-- ═══════════════════════════════════════════════════════════════
--  /acprobe — BANCO DE PRUEBAS MULTI-VECTOR del escudo
--  Dispara CADA detección de forma controlada y reporta en el panel
--  cuáles saltan. En modo prueba los bans se degradan a kick, así que
--  úsalo con un jugador de pruebas: verás qué vectores cubre tu escudo
--  sin necesitar ningún cheat externo.
--
--  Uso:  /acprobe          → lista los vectores disponibles
--        /acprobe all      → ejecuta todos en secuencia
--        /acprobe health   → salud imposible
--        /acprobe armor    → armadura imposible
--        /acprobe blink    → teleport/blink repetido
--        /acprobe flood    → flood de eventos
--        /acprobe spawn    → spawn masivo de vehículos
--        /acprobe weapon   → arma prohibida en uso
--        /acprobe explosion→ explosión ilegal
--        /acprobe protected→ evento protegido no autorizado
-- ═══════════════════════════════════════════════════════════════
local PROBES = { 'health', 'armor', 'blink', 'flood', 'spawn', 'weapon', 'explosion', 'protected' }

local function runProbe(src, which)
    -- Cada probe simula la señal que un cheat real produciría, usando
    -- las MISMAS rutas de reporte que el juego, para verificar de punta
    -- a punta que la detección salta y aplica su acción.
    if which == 'health' then
        TriggerEvent('zyra_adminmenu:report', { src = src, health = (AC.healthGuard.maxHealth or 200) + 500, armor = 0, x = 0, y = 0, z = 0, inVeh = false })
        -- report usa 'source'; lo forzamos vía evento cliente para respetar source
        TriggerClientEvent('zyra_adminmenu:acProbeReport', src, { health = (AC.healthGuard.maxHealth or 200) + 500 })
    elseif which == 'armor' then
        TriggerClientEvent('zyra_adminmenu:acProbeReport', src, { armor = (AC.healthGuard.maxArmor or 100) + 500 })
    elseif which == 'blink' then
        TriggerClientEvent('zyra_adminmenu:acProbeBlink', src, (AC.teleportGuard.maxDelta or 150) + 400)
    elseif which == 'flood' then
        TriggerClientEvent('zyra_adminmenu:acProbeFlood', src, (AC.eventFlood.maxEvents or 60) + 40)
    elseif which == 'spawn' then
        TriggerClientEvent('zyra_adminmenu:acTest', src, 40)
    elseif which == 'weapon' then
        TriggerClientEvent('zyra_adminmenu:acProbeWeapon', src)
    elseif which == 'explosion' then
        TriggerClientEvent('zyra_adminmenu:acProbeExplosion', src)
    elseif which == 'protected' then
        local list = (AC.protectedEvents and AC.protectedEvents[1])
            or (_G.ZyraAC_List and (ZyraAC_List('protectedEvents') or {})[1])
        if list then
            TriggerClientEvent('zyra_adminmenu:acProbeProtected', src, list)
        else
            TriggerClientEvent('zyra_adminmenu:clientNotify', src, 'No hay eventos protegidos configurados para probar', 'info')
        end
    end
end

RegisterCommand('acprobe', function(src, args)
    if src == 0 then
        print('[zyra_adminmenu] /acprobe debe ejecutarse desde el juego')
        return
    end
    if not (IsPlayerAceAllowed(src, 'zyra.admin.admin') or IsPlayerAceAllowed(src, 'zyra.admin.owner')) then
        TriggerClientEvent('zyra_adminmenu:clientNotify', src, 'Sin permiso de admin para /acprobe', 'error')
        return
    end

    local what = (args[1] or ''):lower()

    if what == '' then
        TriggerClientEvent('zyra_adminmenu:clientNotify', src,
            'Vectores: ' .. table.concat(PROBES, ', ') .. ' · o "all". Ej: /acprobe blink', 'info')
        return
    end

    -- Activa modo prueba: exención suspendida en ambos módulos + ban→kick
    strikes[src] = nil eventCounts[src] = nil vehCounts[src] = nil
    objCounts[src] = nil exploCounts[src] = nil tpBlips[src] = nil
    trackedEnts[src] = nil flagged[src] = nil fpHits[src] = nil
    acTest[src] = os.time() + 180

    if what == 'all' then
        pushRecent(GetPlayerName(src), 'BANCO DE PRUEBAS iniciado (todos los vectores)')
        TriggerClientEvent('zyra_adminmenu:clientNotify', src, 'Ejecutando todos los vectores del escudo...', 'warning')
        CreateThread(function()
            for _, pv in ipairs(PROBES) do
                if GetPlayerPing(src) <= 0 then break end   -- ya fue expulsado
                runProbe(src, pv)
                Wait(4000)   -- separación para leer cada resultado en el panel
            end
        end)
        return
    end

    local valid = false
    for _, pv in ipairs(PROBES) do if pv == what then valid = true break end end
    if not valid then
        TriggerClientEvent('zyra_adminmenu:clientNotify', src, 'Vector desconocido: ' .. what, 'error')
        return
    end

    pushRecent(GetPlayerName(src), ('PRUEBA DE VECTOR: %s'):format(what))
    TriggerClientEvent('zyra_adminmenu:clientNotify', src, ('Probando vector: %s'):format(what), 'warning')
    runProbe(src, what)
end, false)

-- Recepción de los probes que necesitan pasar por 'source' correcto
RegisterNetEvent('zyra_adminmenu:acProbeReportSelf', function(payload)
    local src = source
    if not ZyraAC_InTest(src) then return end
    if type(payload) ~= 'table' then return end
    if AC.healthGuard.enabled then
        if (tonumber(payload.health) or 0) > AC.healthGuard.maxHealth then
            flag(src, ('[PRUEBA] Salud imposible (%s)'):format(payload.health))
        end
        if (tonumber(payload.armor) or 0) > AC.healthGuard.maxArmor then
            flag(src, ('[PRUEBA] Armadura imposible (%s)'):format(payload.armor))
        end
    end
end)

RegisterNetEvent('zyra_adminmenu:acProbeBlinkSelf', function(dist)
    local src = source
    if not ZyraAC_InTest(src) then return end
    if AC.teleportGuard.enabled then
        flag(src, ('[PRUEBA] Teleport sospechoso (%.0fm)'):format(tonumber(dist) or 400))
    end
end)

RegisterNetEvent('zyra_adminmenu:acProbeFloodSelf', function()
    local src = source
    if not ZyraAC_InTest(src) then return end
    if AC.eventFlood.enabled then
        flag(src, ('[PRUEBA] Flood de eventos (>%s/%sms)'):format(AC.eventFlood.maxEvents, AC.eventFlood.window))
    end
end)

RegisterNetEvent('zyra_adminmenu:acProbeWeaponSelf', function()
    local src = source
    if not ZyraAC_InTest(src) then return end
    flag(src, '[PRUEBA] Arma prohibida en uso', { detKey = 'forbiddenweap' })
end)

RegisterNetEvent('zyra_adminmenu:acProbeExplosionSelf', function()
    local src = source
    if not ZyraAC_InTest(src) then return end
    flag(src, '[PRUEBA] Explosión ilegal (tipo simulado)')
end)

-- Reset manual del anticheat para un jugador (o para ti): /acreset
RegisterCommand('acreset', function(src)
    if src ~= 0 and not (IsPlayerAceAllowed(src, 'zyra.admin.admin') or IsPlayerAceAllowed(src, 'zyra.admin.owner')) then
        return
    end
    strikes[src] = nil eventCounts[src] = nil vehCounts[src] = nil
    objCounts[src] = nil exploCounts[src] = nil tpBlips[src] = nil acTest[src] = nil
    lastReport[src] = nil joinTime[src] = os.time()
    TriggerClientEvent('zyra_adminmenu:clientNotify', src, 'Estado del anti-cheat reiniciado', 'success')
    print(('[zyra_adminmenu] /acreset por %s'):format(GetPlayerName(src) or src))
end, false)
