-- ═══════════════════════════════════════════════════════════════
--  CATÁLOGO DE DETECCIONES DEL ANTI-CHEAT (shared)
--  status: 'real'  = detección server-side funcional y fiable
--          'heur'  = heurística (indicios, no certeza 100%)
--          'prep'  = preparado (UI + registro, requiere ajuste/entorno)
--  Cada entrada: key, label, desc, cat, status, default(on/off),
--                action por defecto ('ban'|'kick'|'log'|'alert')
-- ═══════════════════════════════════════════════════════════════
ZyraAC = ZyraAC or {}

ZyraAC.Categories = {
    { id = 'combat',   label = 'Combate' },
    { id = 'movement', label = 'Movimiento y cliente' },
    { id = 'entities', label = 'Spawns y entidades' },
    { id = 'events',   label = 'Eventos y protección' },
    { id = 'other',    label = 'Otros' },
    { id = 'lua',      label = 'Lua y comportamiento' },
}

-- status → etiqueta visible en la UI
ZyraAC.StatusLabels = {
    real = 'Funcional',
    heur = 'Heurístico',
    prep = 'Preparado',
}

ZyraAC.Detections = {
    -- ── COMBATE ────────────────────────────────────────────────
    { key = 'aimbot',        label = 'Anti Aimbot',        desc = 'Validación de puntería servidor+cliente y snaps',   cat = 'combat',   status = 'heur', default = false, action = 'log'  },
    { key = 'silentaim',     label = 'Anti Silent Aim',    desc = 'Detección de patrones de flick (cliente)',           cat = 'combat',   status = 'heur', default = false, action = 'log'  },
    { key = 'cheatdirect',   label = 'Cheat Direct (BETA)',desc = 'Escaneo heurístico de menús conocidos por huella',    cat = 'combat',   status = 'prep', default = false, action = 'alert' },
    { key = 'godmode',       label = 'Anti Godmode',       desc = 'Comprobación de salud / invencibilidad',             cat = 'combat',   status = 'heur', default = true,  action = 'log'  },
    { key = 'superpunch',    label = 'Anti Super Punch',   desc = 'Umbral de daño con puños',                           cat = 'combat',   status = 'real', default = true,  action = 'ban'  },
    { key = 'infammo',       label = 'Anti Munición Inf.', desc = 'Munición que no decrece al disparar',                cat = 'combat',   status = 'heur', default = true,  action = 'log'  },
    { key = 'forbiddenweap', label = 'Armas prohibidas',   desc = 'Portar RPG, minigun, railgun…',                      cat = 'combat',   status = 'real', default = true,  action = 'ban'  },

    -- ── MOVIMIENTO Y CLIENTE ───────────────────────────────────
    { key = 'cleartasks',    label = 'Anti Clear Tasks',   desc = 'Abuso de clearPedTasksEvent',                        cat = 'movement', status = 'prep', default = false, action = 'ban'  },
    { key = 'superjump',     label = 'Anti Super Jump',    desc = 'Comprobación de velocidad de salto',                 cat = 'movement', status = 'heur', default = false, action = 'log'  },
    { key = 'noclip',        label = 'Anti NoClip',        desc = 'Detección de noclip',                                cat = 'movement', status = 'heur', default = false, action = 'log'  },
    { key = 'emoteexploit',  label = 'Anti Emote Exploit', desc = 'Hashes de synced-scene/emote en lista negra',        cat = 'movement', status = 'prep', default = false, action = 'ban'  },
    { key = 'noragdoll',     label = 'Anti No Ragdoll',    desc = 'Abuso de ragdoll forzado / sin ragdoll',             cat = 'movement', status = 'prep', default = false, action = 'log'  },
    { key = 'teleport',      label = 'Anti Teleport',      desc = 'Teleport / movimiento imposible',                    cat = 'movement', status = 'heur', default = false, action = 'log'  },
    { key = 'speedhack',     label = 'Anti Speed Hack',    desc = 'Velocidad a pie imposible',                          cat = 'movement', status = 'heur', default = true,  action = 'log'  },
    { key = 'healthrefill',  label = 'Anti Health Refill', desc = 'Recarga de vida instantánea',                        cat = 'movement', status = 'heur', default = true,  action = 'log'  },
    { key = 'infstamina',    label = 'Anti Infinite Stamina', desc = 'Estamina al máximo mientras corres',              cat = 'movement', status = 'heur', default = true,  action = 'log'  },
    { key = 'invincible',    label = 'Anti Invincibility', desc = 'Invencibilidad (pruebas)',                           cat = 'movement', status = 'heur', default = true,  action = 'log'  },
    { key = 'invisible',     label = 'Anti Invisibility',  desc = 'Invisibilidad',                                      cat = 'movement', status = 'heur', default = true,  action = 'log'  },
    { key = 'vehspeed',      label = 'Anti Vehicle Speed', desc = 'Hacks de velocidad de vehículo',                     cat = 'movement', status = 'heur', default = true,  action = 'log'  },
    { key = 'vehpower',      label = 'Anti Vehicle Power', desc = 'Hacks de potencia de vehículo',                      cat = 'movement', status = 'prep', default = false, action = 'log'  },
    { key = 'invisveh',      label = 'Anti Invisible Veh.',desc = 'Vehículo invisible o alpha-0 al conducir',           cat = 'movement', status = 'heur', default = true,  action = 'log'  },
    { key = 'vehgravity',    label = 'Anti Vehicle Gravity', desc = 'Modificación de gravedad de vehículo',             cat = 'movement', status = 'prep', default = false, action = 'log'  },
    { key = 'vehdeletion',   label = 'Vehicle Deletion',   desc = 'Borrado del vehículo de un jugador en uso',          cat = 'movement', status = 'prep', default = false, action = 'log'  },
    { key = 'resurrect',     label = 'Anti Resurrect',     desc = 'Revivir / resucitar no autorizado',                  cat = 'movement', status = 'prep', default = false, action = 'log'  },

    -- ── SPAWNS Y ENTIDADES ─────────────────────────────────────
    { key = 'entityspam',    label = 'Spawn masivo',       desc = 'Crear vehículos/props en masa por script',          cat = 'entities', status = 'real', default = true,  action = 'log'  },
    { key = 'blockedveh',    label = 'Vehículos prohibidos', desc = 'Tanques, jets militares…',                         cat = 'entities', status = 'real', default = true,  action = 'ban'  },
    { key = 'explosions',    label = 'Explosiones ilegales', desc = 'Explosiones de lista negra o exceso',              cat = 'entities', status = 'real', default = true,  action = 'ban'  },
    { key = 'attachveh',     label = 'Attach malicioso',   desc = 'Adjuntar entidades a jugadores (trolling)',          cat = 'entities', status = 'prep', default = false, action = 'ban'  },

    -- ── EVENTOS Y PROTECCIÓN ───────────────────────────────────
    { key = 'eventflood',    label = 'Event Abuse',        desc = 'Rate-limit de disparo de eventos',                  cat = 'events',   status = 'real', default = true,  action = 'ban'  },
    { key = 'eventblacklist',label = 'Event Blacklist',    desc = 'Eventos en lista negra',                            cat = 'events',   status = 'real', default = true,  action = 'ban'  },
    { key = 'protectedevents', label = 'Protección eventos', desc = 'Solo el recurso permitido dispara eventos protegidos', cat = 'events', status = 'real', default = true, action = 'ban' },
    { key = 'baneventtrigger', label = 'Eventos de ban',   desc = 'Eventos de servidor prohibidos',                    cat = 'events',   status = 'real', default = true,  action = 'ban'  },
    { key = 'economy',       label = 'Protección economía',desc = 'Dinero/items del aire, transferencias sin fondos',   cat = 'events',   status = 'real', default = true,  action = 'log'  },
    { key = 'resourcestop',  label = 'Resource Stop',      desc = 'Aviso al parar recursos protegidos',                cat = 'events',   status = 'real', default = true,  action = 'log'  },

    -- ── OTROS ──────────────────────────────────────────────────
    { key = 'particles',     label = 'Anti Particles',     desc = 'Abuso de PtFx',                                      cat = 'other',    status = 'prep', default = true,  action = 'log'  },
    { key = 'illegalpeds',   label = 'Anti Illegal Peds',  desc = 'Modelos de ped bloqueados',                          cat = 'other',    status = 'real', default = true,  action = 'ban'  },
    { key = 'tazermods',     label = 'Anti Tazer Mods',    desc = 'Abuso de evento de táser',                           cat = 'other',    status = 'prep', default = false, action = 'log'  },
    { key = 'chatprofanity', label = 'Chat Profanity',     desc = 'Filtro de palabras',                                cat = 'other',    status = 'prep', default = false, action = 'log'  },
    { key = 'blacklistanims',label = 'Blacklist Anims',    desc = 'Animaciones bloqueadas',                             cat = 'other',    status = 'prep', default = false, action = 'log'  },
    { key = 'blacklistcmds', label = 'Blacklist Commands', desc = 'Comandos bloqueados',                               cat = 'other',    status = 'prep', default = false, action = 'ban'  },
    { key = 'platechanger',  label = 'Anti Plate Changer', desc = 'Lista negra de matrículas',                          cat = 'other',    status = 'prep', default = false, action = 'log'  },
    { key = 'spectate',      label = 'Anti Spectate/FreeCam', desc = 'Espectar y free cam (view mode 4)',              cat = 'other',    status = 'heur', default = true,  action = 'log'  },
    { key = 'fingerprints',  label = 'Huellas de menús',   desc = 'Etiqueta la familia de menús conocidos',            cat = 'other',    status = 'real', default = true,  action = 'log'  },

    -- ── LUA Y COMPORTAMIENTO ───────────────────────────────────
    { key = 'luainjection',  label = 'Lua Injection',      desc = 'Detección de executor / loadstring',                cat = 'lua',      status = 'prep', default = false, action = 'ban'  },
    { key = 'overlayesp',    label = 'Overlay / ESP',      desc = 'Heurística de hacks visuales',                       cat = 'lua',      status = 'heur', default = true,  action = 'log'  },
    { key = 'behavioral',    label = 'Comportamiento',     desc = 'Otras heurísticas de comportamiento',                cat = 'lua',      status = 'heur', default = true,  action = 'log'  },
    { key = 'antirpf',       label = 'Anti RPF',           desc = 'Archivos de juego modificados (NoRecoil, GodMod…)',   cat = 'lua',      status = 'prep', default = true,  action = 'log'  },
    { key = 'frozenentity',  label = 'Frozen Entity',      desc = 'Ped congelado (con tolerancia noclip)',              cat = 'lua',      status = 'heur', default = true,  action = 'log'  },
}

-- Umbrales configurables (Ajustes)
ZyraAC.Thresholds = {
    { key = 'teleportCooldown', label = 'Cooldown de teletransporte', unit = 'ms',    default = 2000 },
    { key = 'maxRunSpeed',      label = 'Velocidad máxima a pie',      unit = 'units', default = 15   },
    { key = 'healthCooldown',   label = 'Cooldown de recarga de vida', unit = 'ms',    default = 5000 },
    { key = 'maxVehSpeedMult',  label = 'Multiplicador vel. vehículo', unit = 'x',     default = 1.5  },
    { key = 'punchDamage',      label = 'Umbral de daño con puños',    unit = 'dmg',   default = 500  },
    { key = 'eventWindow',      label = 'Ventana de abuso de eventos', unit = 'sec',   default = 1    },
    { key = 'maxVehiclesPerMin',label = 'Vehículos por minuto',        unit = 'veh',   default = 12   },
    { key = 'maxObjectsPerMin', label = 'Props por minuto',            unit = 'obj',   default = 40   },
    -- Umbrales de la extensión (Armas): afinables desde el panel
    { key = 'weaponDamageMax',  label = 'Daño máx. por golpe (mod)',   unit = 'dmg',   default = 600  },
    { key = 'fireMaxPerEvent',  label = 'Focos de fuego por evento',   unit = 'fire',  default = 25   },
}

-- Acciones posibles por detección
ZyraAC.Actions = { 'ban', 'kick', 'log', 'alert' }
ZyraAC.ActionLabels = { ban = 'Banear', kick = 'Expulsar', log = 'Registrar', alert = 'Avisar' }

-- ═══════════════════════════════════════════════════════════════
--  EXTENSIÓN UI — Secciones estilo panel (Spawns, Armas, Logs, General)
--  Añadido para el centro de configuración del panel Zyra.
--  Los escalares (bool/number/text) viven en ACState.settings[key].
--  Las listas viven en ACState.lists[key].
-- ═══════════════════════════════════════════════════════════════

-- ── ARMAS: detecciones anti-armas / munición / proyectiles / explosiones
-- todas las funciones están desbloqueadas en Zyra Store
ZyraAC.WeaponDetections = {
    { key = 'antiExplosions',   label = 'Anti Explosions',      desc = 'Tipos de explosión bloqueados',            default = false, locked = false},
    { key = 'explosionFilter',  label = 'Explosion Filter',     desc = 'Lista blanca/negra de tipos de explosión', default = false, locked = false},
    { key = 'antiGiveWeapon',   label = 'Anti Give Weapon',     desc = 'giveWeaponEvent',                          default = true,  locked = false },
    { key = 'antiRemoveWeapon', label = 'Anti Remove Weapon',   desc = 'removeWeaponEvent',                        default = true,  locked = false },
    { key = 'antiIllegalWeap',  label = 'Anti Illegal Weapons', desc = 'Armas en lista negra',                     default = true,  locked = false },
    { key = 'antiDamageMod',    label = 'Anti Damage Modifier', desc = 'Modificador de daño de arma',              default = true,  locked = false },
    { key = 'antiProjectiles',  label = 'Anti Projectiles',     desc = 'Validación de proyectiles',                default = true,  locked = false },
    { key = 'antiFire',         label = 'Anti Fire',            desc = 'Abuso del evento de fuego',                default = true,  locked = false },
    { key = 'antiAmmoRefill',   label = 'Anti Ammo Refill',     desc = 'Trucos de recarga de munición',            default = true,  locked = false },
    { key = 'weaponExplosion',  label = 'Weapon / Explosion',   desc = 'Abuso de armas y explosiones',             default = false, locked = false},
    { key = 'antiSpoofWeapon',  label = 'Anti Spoof Weapon',    desc = 'Detección de hash/spoof de arma',          default = false, locked = false},
    { key = 'antiIllegalKill',  label = 'Anti Illegal Kill',    desc = 'Patrones de kill exploit (silent, Tz…)',   default = false, locked = false},
}

-- Tipos de explosión/proyectil disponibles (id oficial de FiveM → etiqueta)
ZyraAC.ExplosionTypes = {
    { id = 2,  label = 'Sticky bomb' },     { id = 3,  label = 'Molotov' },
    { id = 4,  label = 'Rocket' },          { id = 5,  label = 'Tank shell' },
    { id = 6,  label = 'Hi octane' },       { id = 7,  label = 'Car' },
    { id = 8,  label = 'Plane' },           { id = 9,  label = 'Petrol pump' },
    { id = 10, label = 'Bike' },            { id = 11, label = 'Dir steam' },
    { id = 24, label = 'Explosion' },       { id = 25, label = 'Programmable AR' },
    { id = 27, label = 'Train' },           { id = 28, label = 'Barrel' },
    { id = 32, label = 'Plane rocket' },    { id = 33, label = 'Vehicle bullet' },
    { id = 35, label = 'Bird crap' },       { id = 36, label = 'Railgun' },
}

-- ── REGISTRAR EN CONSOLA (logs) ────────────────────────────────
ZyraAC.LogCategories = {
    { key = 'connections',  label = 'Log Connections to console' },
    { key = 'objects',      label = 'Log Objects to console' },
    { key = 'peds',         label = 'Log Peds to console' },
    { key = 'vehicles',     label = 'Log Vehicles to console' },
    { key = 'shooting',     label = 'Log Shooting to console' },
    { key = 'punching',     label = 'Log Punching to console' },
    { key = 'deaths',       label = 'Log Deaths to console' },
    { key = 'explosions',   label = 'Log Explosions to console' },
    { key = 'entityspam',   label = 'Log Entity Spam to console' },
    { key = 'blockedent',   label = 'Log Blocked Entity to console' },
    { key = 'events',       label = 'Log Events to console' },
    { key = 'detections',   label = 'Log Detections to console' },
    { key = 'actions',      label = 'Log Actions to console' },
    { key = 'resourcestop', label = 'Log Resource Stop to console' },
    { key = 'weapons',      label = 'Log Weapons to console' },
    { key = 'system',       label = 'Log System to console' },
}

-- ── SPAWNS Y ENTIDADES (límites + lista blanca estricta) ───────
-- Escalares numéricos/bool → ACState.settings[key]
ZyraAC.SpawnDefs = {
    limits = {
        -- Defaults afinados para minimizar falsos positivos en juego real
        -- (solo cuentan entidades de SCRIPT del jugador). Ajústalos en el panel.
        { ent = 'ped',   label = 'Ped',      maxKey = 'spawn_ped_max',  winKey = 'spawn_ped_win',  maxDef = 5,  winDef = 8 },
        { ent = 'veh',   label = 'Vehículo', maxKey = 'spawn_veh_max',  winKey = 'spawn_veh_win',  maxDef = 3,  winDef = 8 },
        { ent = 'obj',   label = 'Objeto',   maxKey = 'spawn_obj_max',  winKey = 'spawn_obj_win',  maxDef = 20, winDef = 8 },
    },
    recallKey  = 'spawn_recall',  recallDef = 100,     -- Tiempo de recuerdo (s)
    actionKey  = 'spawn_action',  actionDef = 'ban',   -- Acción ante violación
    strictKey  = 'spawn_strict',  strictDef = false,   -- Modo estricto
    warnKey    = 'spawn_warnms',  warnDef   = 10000,   -- Ventana de aviso (ms)
}

-- ── AJUSTES: General / Sistema de bans / Gestión de conexión ───
-- type: 'bool' | 'text' | 'number' ; group: sección de la pestaña General
ZyraAC.GeneralDefs = {
    -- General
    { key = 'globalBans',    type = 'bool',   group = 'general', label = 'Usar bans globales',                      desc = 'Comparte bans con la red global.',                 default = false },
    { key = 'ipBan',         type = 'bool',   group = 'general', label = 'Activar ban de IP',                       desc = 'Añade la IP al banear.',                           default = true  },
    { key = 'antiVpn',       type = 'bool',   group = 'general', label = 'Anti VPN / Proxy (bloquear al conectar)', desc = 'Rechaza conexiones tras VPN/proxy.',               default = true  },
    { key = 'antiSpoofer',   type = 'bool',   group = 'general', label = 'Anti Spoofer (HWID spoofeado)',           desc = 'Detecta evasores con HWID falso.',       default = false, locked = false},
    { key = 'devMode',       type = 'bool',   group = 'general', label = 'Modo desarrollo (solo registrar)',        desc = 'No expulsa ni banea; solo registra.',              default = false },
    { key = 'debug',         type = 'bool',   group = 'general', label = 'Debug (consola detallada)',               desc = 'Salida detallada en consola.',                     default = false },
    { key = 'adminWlTx',     type = 'bool',   group = 'general', label = 'Lista blanca de admins TX',               desc = 'Exime a admins de txAdmin.',                       default = false },
    { key = 'actionMessage', type = 'text',   group = 'general', label = 'Mensaje de acción',                       desc = 'Se muestra al expulsar/banear en el juego.',       default = 'Conociste al Anticheat de Zyra Store' },
    { key = 'defaultBanTime',type = 'number', group = 'general', label = 'Tiempo de ban por defecto (s, 0 = permanente)', desc = '',                                            default = 0 },
    { key = 'banCardLine',   type = 'text',   group = 'general', label = 'Tarjeta de rechazo — línea editable',     desc = 'Se muestra al conectarse un baneado.',             default = 'You have been anti-cheat banned. Please provide the information below in your appeal.' },
    { key = 'discordUrl',    type = 'text',   group = 'general', label = 'URL del botón de Discord',                desc = 'Enlace del botón de la tarjeta de ban.',           default = '' },

    -- Sistema de bans
    { key = 'banSystem',     type = 'bool',   group = 'bans', label = 'Activar sistema de bans',        desc = '',                                     default = true },
    { key = 'evidenceClips', type = 'bool',   group = 'bans', label = 'Recolección de pruebas (clipping)', desc = '',                                  default = true },
    { key = 'gameplayRec',   type = 'bool',   group = 'bans', label = 'Activar grabación de jugabilidad', desc = '',                                   default = true },
    { key = 'logUnbans',     type = 'bool',   group = 'bans', label = 'Registrar desbans en Discord',   desc = '',                                     default = true },

    -- Gestión de conexión
    { key = 'antiXss',       type = 'bool',   group = 'conn', label = 'Anti inyección XSS',           desc = '',                                       default = true },
    { key = 'antiConnDup',   type = 'bool',   group = 'conn', label = 'Anti duplicación de conexión', desc = '',                                       default = true },
    { key = 'reqDiscord',    type = 'bool',   group = 'conn', label = 'Requerir Discord vinculado',   desc = '',                                       default = true },
    { key = 'reqAlnum',      type = 'bool',   group = 'conn', label = 'Requerir nombre alfanumérico', desc = '',                                       default = false },
    { key = 'reqBeta',       type = 'bool',   group = 'conn', label = 'Requerir modo beta',           desc = '',                                       default = false },

    -- Anti-Dump / protección del recurso
    { key = 'antiDump',          type = 'bool', group = 'antidump', label = 'Activar Anti-Dump',                     desc = 'Protección contra volcado/robo del recurso.',        default = true },
    { key = 'antiDumpResources', type = 'bool', group = 'antidump', label = 'Bloquear recursos dumper conocidos',    desc = 'Impide arrancar recursos de volcado conocidos.',     default = true },
    { key = 'antiDumpEvents',    type = 'bool', group = 'antidump', label = 'Detectar eventos de dumpers/menús',     desc = 'Sanciona el disparo de eventos de dump/menús.',      default = true },
    { key = 'antiDumpIntegrity', type = 'bool', group = 'antidump', label = 'Verificar integridad del panel',        desc = 'Anti-tamper del HTML/JS del panel (checksum).',      default = true },
    { key = 'antiDumpKickOnly',  type = 'bool', group = 'antidump', label = 'Solo expulsar (no banear) en dump',     desc = 'Si está activo, un intento de dump expulsa en vez de banear.', default = false },
}

ZyraAC.GeneralGroups = {
    { id = 'general', label = 'General',              desc = 'Comportamiento básico, opciones de desarrollo y lista blanca de admins.' },
    { id = 'bans',    label = 'Sistema de bans',      desc = 'Recolección de pruebas, grabación de jugabilidad y registro de desbans.' },
    { id = 'conn',    label = 'Gestión de conexión',  desc = 'Requisitos y registro de las conexiones de jugadores.' },
    { id = 'antidump',label = 'Anti-Dump',            desc = 'Protección del recurso contra volcado/robo (dumpers, menús y anti-tamper).' },
}

-- Nombres/patrones de recursos dumper conocidos (bloqueados al arrancar)
ZyraAC.DumperResources = {
    'dumper', 'luadump', 'resourcedump', 'resdump', 'fivemdump', 'cfxdump',
    'dumpfivem', 'server_dump', 'stealer', 'leaker', 'nachov', 'lua_dumper',
}
-- Eventos típicos disparados por menús/dumpers (sanción si un jugador los dispara)
ZyraAC.DumperEvents = {
    'dumper:start', 'dump:resources', 'nachov:dump', 'luadump:exec',
    'menu:dumpEvents', 'exploit:dump', 'cheat:dump',
}
