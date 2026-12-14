fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'karox-ac'
author 'nikco'
description 'KaroX AC — FiveM AntiCheat made by nikco with TX Whitelist, In-Game NUI & Live Web Panel'
version '1.0.0'

ui_page 'html/index.html'

shared_scripts {
    'shared/config.lua'
}

client_scripts {
    'client/main.lua',
    'client/detections.lua'
}

server_scripts {
    'server/tx_whitelist.lua',
    'server/punishments.lua',
    'server/detections.lua',
    'server/api.lua'
}

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/logo.png'
}
