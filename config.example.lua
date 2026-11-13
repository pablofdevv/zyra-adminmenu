-- ═══════════════════════════════════════════════════════════════
--  EJEMPLO DE CONFIGURACIÓN SENSIBLE (zyra_adminmenu)
--  Este archivo NO lo carga el manifiesto. Sirve como plantilla para
--  los valores específicos de cada servidor, que van en config.lua.
--  Todos los valores son marcadores. Sustitúyelos en TU config.lua.
-- ═══════════════════════════════════════════════════════════════

-- URL del webhook de Discord donde se envían detecciones y sanciones.
-- Déjalo vacío para desactivar el envío a Discord.
Config.DiscordWebhook = "https://discord.com/api/webhooks/PLACEHOLDER/PLACEHOLDER"

-- Identificadores FiveM (license:...) con acceso al panel.
-- Formato: "license:" seguido de 40 caracteres hexadecimales.
Config.AllowedLicenses = {
    "license:PLACEHOLDER_LICENSE_1",
    "license:PLACEHOLDER_LICENSE_2",
}

-- Identificadores FiveM que pueden editar credenciales del personal.
-- Si la lista está vacía, la primera licencia de AllowedLicenses es owner.
Config.OwnerLicenses = {
    "license:PLACEHOLDER_OWNER_LICENSE",
}
