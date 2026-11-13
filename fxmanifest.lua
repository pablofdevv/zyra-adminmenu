fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'zyra_adminmenu'
author 'Zyra Store'
description 'Panel de administración Zyra Store + Escudo Anti-Cheat | Bridge QBCore/ESX/Qbox'
version '2.3.0'

-- Multi Stream (ver pantallas de jugadores) requiere el recurso
-- 'screenshot-basic' iniciado ANTES que este. Sin él, el panel sigue
-- funcionando: las pantallas muestran "Requiere screenshot-basic".

shared_scripts {
    'config.lua',
    'locales/*.lua',
    'config_ac.lua',
    'shared/ac_catalog.lua'
}

client_scripts {
    'bridge/client.lua',
    'client/client.lua',
    'client/protect.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/server.lua',
    'server/ac_shim.lua',
    'server/server.lua',
    'server/ac_config.lua',
    'server/anticheat.lua',
    'server/ac_enforce.lua',
    'server/ac_antidump.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/fonts/**/*',
    'html/app.js',
    'html/sounds/**/*',
    'html/img/**/*',
    'data/*.json',
    'sql/*.sql',
    'locales/*.lua'
}
