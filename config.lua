Config = Config or {}

-- Interface/script language: "en" or "es"
Config.Locale = "es"
-- Framework: "auto", "qbcore", "esx" or "qbox".
-- auto detection priority: qbx_core -> qb-core -> es_extended.
-- The selected core resource must start before zyra_adminmenu.
Config.Framework = "auto"

-- ESX does not include a universal shared vehicle catalog. Add vehicles here
-- when using ESX so the "Give vehicle" selector can list them.
-- QBCore/Qbox obtain their catalogs from the framework automatically.
Config.VehicleCatalog = {
    -- adder = { name = "adder", model = "adder", brand = "Truffade", category = "super" },
}

-- ═══════════════════════════════════════════════════════════════
--  DISCORD WEBHOOK (Zyra Store)
--  Pega aquí la URL de tu webhook. Todas las detecciones del
--  anti-cheat y las sanciones se envían a Discord, donde quedan
--  guardadas PARA SIEMPRE (en el panel duran hasta cada reinicio).
-- ═══════════════════════════════════════════════════════════════
Config.DiscordWebhook = "" -- ej. "https://discord.com/api/webhooks/xxxx/yyyy"

Config = Config or {}

-- Clothing menu to open when using "Change skin" from the admin panel.
-- Options: "qb-clothing" or "illenium-appearance"
Config.ClothingMenu = "illenium-appearance"

-- When using "Manage money" and selecting "Efectivo", this item will be given to the target player's inventory.
-- Make sure the item exists in QBCore.Shared.Items.
Config.CashItem = "cash"

-- Licenses allowed to open the panel (FiveM identifiers, e.g. "license:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx")
Config.AllowedLicenses = {
    "license:XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
    "license:XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
    "license:XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
    "license:XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
     "license:XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
}

-- Per-user local credentials (NOT txAdmin).
-- Each license can have its own username/password.
Config.LocalAccounts = {
}

-- Licenses that can edit other staff credentials from the Staff modal.
-- If empty, the first license in AllowedLicenses will be treated as Owner.
Config.OwnerLicenses = {
    "license:XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
    "license:XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX",
}

-- If true and LocalAccounts has an entry for the user, require the login form.
-- If false, whitelist is enough and the login button will just continue.
Config.RequireLocalLogin = false

-- Persist local accounts to a json file (inside this resource).
-- This lets "Save changes" survive restarts.
Config.AccountsFile = "data/accounts.json"


-- CK (Character Kill) settings
-- Tables to delete rows from when deleting a character (citizenid).
-- Adjust to your server's schema/resources if needed.
Config.CKDeleteTables = {
    "players",
    "player_vehicles",
    "player_outfits",
    "player_contacts",
    "player_houses",
    "player_apartments",
    "zyrastore_names"
}

-- If the selected character is currently online, the player will be dropped before deleting.
Config.CKDropIfOnline = true

-- Default garage name used when giving vehicles (player_vehicles.garage)
Config.GiveVehicleDefaultGarage = 'pillboxgarage'


-- Persist total playtime used by the Settings profile card
Config.PlaytimeFile = "data/playtime.json"


Config.GroupsFile = "data/groups.json"


-- Quick access mini menu
Config.QuickAccessMenuKey = "F7"
Config.QuickAccessDefaultBinds = {
    noclip = "N",
    invisibility = "I",
    deletecar = "X"
}


-- ═══════════════════════════════════════════════════════════════
--  ANTI-CHEAT: el interruptor para activar/desactivar el escudo
--  está en config_ac.lua → Config.UseZyraAnticheat (true/false).
--  Ponlo en false si usas Vanity, FiveGuard u otro anti-cheat.
-- ═══════════════════════════════════════════════════════════════
