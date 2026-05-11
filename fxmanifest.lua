--[[
    CFBR Guincho — App Guincho + Job Guincheiro
    Decreto Nº 014 — Documento Constitucional CFBR v4.0
    Stack: QBOX + ox_lib + ox_target + ox_inventory + oxmysql + NPWD
]]

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'cfbr_guincho'
author      'CFBR — Carburados e Forjados Brasil'
description 'Sistema de App Guincho + Job Guincheiro (Decreto Nº 014)'
version     '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/shared.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/database.lua',
    'server/payments.lua',
    'server/npc_missions.lua',
    'server/jobs.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
    'client/vehicles.lua',
    'client/blips.lua',
    'client/animations.lua',
}

-- Recursos do app NPWD (carregados pelo NPWD via manifest, mas também declarados aqui)
files {
    'npwd/manifest.json',
    'npwd/icon.png',
    'npwd/src/App.tsx',
    'npwd/src/ClientView.tsx',
    'npwd/src/GuincheiroView.tsx',
    'npwd/src/styles.css',
}

dependencies {
    'qbx_core',
    'ox_lib',
    'ox_target',
    'oxmysql',
    'npwd',
}
