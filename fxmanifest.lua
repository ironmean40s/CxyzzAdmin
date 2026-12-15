fx_version 'cerulean'
game 'gta5'

name 'CxyzzAdmin'
author '.ironmean & jtjakub10'
description 'Standalone admin menu with ACE permissions'
version '1.0.0'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/logo.png',
    'html/icons/*.png'
}

shared_script 'config.lua'

client_script 'client.lua'
server_script 'server.lua'