fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'prp-boosting'
description 'PRP boosting resource'

ui_page 'ui/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'sh_config.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'sv_config.lua',
    'server/classes/contract.lua',
    'server/classes/listing.lua',
    'server/missions/_mission.lua',
    'server/missions/pre/*.lua',
    'server/missions/steal/*.lua',
    'server/missions/middle/*.lua',
    'server/missions/deliver/*.lua',
    'server/missions/vinDeliver/*.lua',
    'server/levels.lua',
    'server/actionHistory.lua',
    'server/generation.lua',
    'server/main.lua'
}

client_scripts {
    'client/editable_client.lua',
    'client/main.lua',
    'client/mission.lua',
    'client/modules/*.lua'
}

files {
    'locales/*.json',
    'ui/index.html',
    'ui/assets/*',
    'ui/img/**/*.png',
    'ui/img/**/*.webp'
}

dependencies {
    'ox_lib',
    'oxmysql',
    'prp-bridge'
}
