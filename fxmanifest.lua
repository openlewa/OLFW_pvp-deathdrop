fx_version 'cerulean'
game 'gta5'

name 'pvp-deathdrop'
author 'openlewa'
description 'Drop inventory (except hotbar) and cash on hospital respawn'
version '1.0.0'

lua54 'yes'
use_experimental_fxv2_oal 'yes'

shared_script 'config.lua'

client_script 'client.lua'

server_script 'server.lua'

dependencies {
    'ox_inventory',
    'nd-pvp-bridge'
}
