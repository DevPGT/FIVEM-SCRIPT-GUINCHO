--[[
    client/animations.lua — Animações de engatar/desengatar veículo no flatbed.
    Sem progressbar pesado — usa lib.progressBar do ox_lib.
]]

Animations = {}

--[[ Toca animação curta de "trabalhar embaixo do caminhão". ]]
function Animations.PlayHook()
    local ped = PlayerPedId()
    local dict = 'mini@repair'
    lib.requestAnimDict(dict, 2000)

    if lib.progressBar then
        lib.progressBar({
            duration = 4000,
            label = 'Operando guincho...',
            useWhileDead = false,
            canCancel = false,
            disable = { car = true, move = true, combat = true },
            anim = { dict = dict, clip = 'fixing_a_ped', flag = 49 },
        })
    else
        TaskPlayAnim(ped, dict, 'fixing_a_ped', 8.0, -8.0, 4000, 49, 0, false, false, false)
        Wait(4000)
        ClearPedTasks(ped)
    end
    RemoveAnimDict(dict)
end
