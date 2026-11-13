-- ═══════════════════════════════════════════════════════════════
--  CONFIG DEL ANTI-CHEAT (shared: cliente y servidor)
-- ═══════════════════════════════════════════════════════════════
Config = Config or {}

-- ┌─────────────────────────────────────────────────────────────┐
-- │  INTERRUPTOR MAESTRO DEL ESCUDO ANTI-CHEAT                   │
-- │                                                             │
-- │  true  = el escudo Zyra está ACTIVO (detección + sanción)  │
-- │  false = escudo APAGADO. El panel de administración sigue   │
-- │          funcionando igual. Úsalo si prefieres tu propio    │
-- │          anti-cheat (Vanity, FiveGuard, etc.) — así no hay  │
-- │          conflictos ni dobles detecciones.                  │
-- └─────────────────────────────────────────────────────────────┘
Config.UseZyraAnticheat = true

Config.AntiCheat = {
    enabled = Config.UseZyraAnticheat,
    action = 'kick',
    graceSeconds = 90,

    autoPurge = { enabled = true, keepSeconds = 300, onDrop = true },
    alerts = { enabled = true, sound = true, showFullId = true },

    fingerprints = {
        enabled = true,
        signatures = {
            ['eulen'] = 'Eulen',
            ['redengine'] = 'RedENGINE',
            ['redengine:notify'] = 'RedENGINE',
            ['lynx'] = 'Lynx',
            ['desudo'] = 'Desudo',
            ['hx_'] = 'HX',
            ['skiddieporn'] = 'Menú genérico',
            ['tsunami'] = 'Tsunami',
            ['brutan'] = 'Brutan',
        },
    },

    combat = {
        enabled = true,
        alertOnly = true,
        godmode = true,
        infiniteAmmo = true,
        rapidFire = true,
        forbiddenWeapons = {
            -- Lanzadores / explosivos
            `WEAPON_RPG`, `WEAPON_GRENADELAUNCHER`, `WEAPON_GRENADELAUNCHER_SMOKE`,
            `WEAPON_HOMINGLAUNCHER`, `WEAPON_COMPACTLAUNCHER`, `WEAPON_FIREWORK`,
            -- Cadencia / calibre imposible
            `WEAPON_MINIGUN`, `WEAPON_RAILGUN`, `WEAPON_RAILGUNXM3`,
            -- Antiaéreo / vehicular
            `WEAPON_STINGER`,
            -- Explosivos colocables usados para reventar zonas
            `WEAPON_STICKYBOMB`, `WEAPON_PROXMINE`, `WEAPON_PIPEBOMB`,
            -- Gas / molotov spam (troleo de área). Quita estas dos si tu RP
            -- las usa de forma legítima.
            `WEAPON_MOLOTOV`, `WEAPON_BZGAS`,
        },
    },
    movement = { enabled = true, alertOnly = true, speedHack = true, maxRunSpeed = 12.0 },

    -- Solo vehículos MILITARES / de destrucción y los típicos de troleo
    -- (tanques, cazas, el platillo, el zeppelin, oppressor, etc.).
    -- NO se incluye ningún coche, moto, avión civil ni barco normal.
    forbiddenVehicles = {
        -- Tanques y blindados con cañón/torreta
        `rhino`, `khanjali`, `barrage`, `halftrack`, `apc`,
        `insurgent`, `insurgent2`, `insurgent3`, `technical`, `technical2`, `technical3`,
        `trailersmall2`, -- Anti-Aircraft Trailer (torreta)
        `scarab`, `scarab2`, `scarab3`, `menacer`, `vetir`,
        -- Cazas y aviones de guerra
        `hydra`, `lazer`, `besra`, `bombushka`, `volatol`, `rogue`,
        `nokota`, `pyro`, `molotok`, `starling`, `seabreeze`, `strikeforce`,
        `alkonost`, `tula`,
        -- Helicópteros de ataque
        `savage`, `hunter`, `annihilator`, `annihilator2`, `akula`,
        `valkyrie`, `valkyrie2`, `buzzard`, -- buzzard (armado); buzzard2 es civil
        -- Oppressor y otros "griefer specials"
        `oppressor`, `oppressor2`, `deluxo`, `stromberg`, `toreador`,
        -- Naves / vehículos "meme" para trolear
        `thruster`,                  -- Jetpack
        `ufo`,                       -- Platillo volante (si tu build lo tiene)
        `blimp`, `blimp2`, `blimp3`, -- Zeppelins
        `dinghy`,                    -- (déjalo solo si en tu server se usa para grief; si no, quítalo)
        -- Ruedas-bomba / coches con armas montadas de forma nativa
        `ruiner2`, `dominator4`, `dominator5`, `dominator6`,
        `imperator`, `imperator2`, `imperator3`, `slamvan4`, `slamvan5`, `slamvan6`,
        `nightshark`, `boxville5`, `tampa3`, `zr380`, `zr3802`, `zr3803`,
        `caracara`, `brioso`, -- (revisa: brioso es civil, inclúyelo solo si aplica)
    },

    -- Props / objetos usados para CRASHEAR o trolear (spawn de objetos
    -- gigantes, invisibles, o modelos que rompen el cliente). Se sancionan
    -- al ser spawneados como entidad de script.
    forbiddenProps = {
        -- Contenedores / objetos enormes usados para bloquear zonas o crashear
        `prop_container_ld_pu`, `prop_container_ld`, `prop_container_03b`,
        `prop_water_ramp_03`, `prop_mp_ramp_01`, `prop_mp_ramp_02`, `prop_mp_ramp_03`,
        -- Cargo / cajas gigantes de spawn masivo
        `prop_cargo_pallet_01`, `prop_pallet_02`,
        -- Objetos conocidos por reventar el render / físicas al spamear
        `prop_beachball_02`, `stt_prop_stunt_bblock_huge`,
        `stt_prop_stunt_bblock_gap`, `stt_prop_stunt_track_grnda`,
        `prop_dummy_01`, `prop_dummy_car`, `prop_dummy_light_amber`,
    },

    eventFlood = { enabled = true, maxEvents = 250, window = 10000 },
    explosions = {
        enabled = true,
        maxPerMinute = 6,
        blacklist = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 24, 25, 27, 28 }
    },
    entitySpam = { enabled = true, maxVehiclesPerMin = 12, maxObjectsPerMin = 40 },
    healthGuard = { enabled = false },
    teleportGuard = { enabled = false, strikes = 3, maxDelta = 120.0, interval = 5000 },

    protectedEvents = {
        'qb-banking:server:setAccountBalance', 'qb-banking:server:AddMoney',
        'banking:server:AddMoney', 'QBCore:Server:AddMoney',
        'qb-inventory:server:AddItem', 'QBCore:Server:SetMetaData',
        'qb-management:server:fundBusiness', 'qb-management:server:withdrawMoney',
        'qb-management:server:depositMoney', 'esx_addonaccount:getSharedAccount',
        'esx:giveInventoryItem', 'esx_society:withdrawMoney',
        'esx_society:depositMoney', 'esx_billing:sendBill', 'bank:transfer',
    },
    economyGuard = {
        enabled = true,
        maxTransfer = 5000000,
        transferEvent = 'banking:server:transferMoney'
    },

    strikesToKick = 2,
    strikesToBan = 4,
    banMinutes = 0,
}
