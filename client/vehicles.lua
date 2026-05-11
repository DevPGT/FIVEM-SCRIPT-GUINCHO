--[[
    client/vehicles.lua — Attach/detach do veículo alvo no flatbed.
]]

Vehicles = {}

local attachedEntity = nil

function Vehicles.IsAttached()
    return attachedEntity ~= nil and DoesEntityExist(attachedEntity)
end

--[[ Pega o flatbed do jogador (precisa estar dirigindo ou estar próximo). ]]
local function getOwnTowTruck()
    local ped = PlayerPedId()
    -- Primeiro: veículo atual
    local v = GetVehiclePedIsIn(ped, false)
    if v ~= 0 and GetEntityModel(v) == joaat(Config.TowTruckModel) then return v end
    -- Senão: mais próximo
    local pcoords = GetEntityCoords(ped)
    local closest = GetClosestVehicle(pcoords.x, pcoords.y, pcoords.z, 8.0, joaat(Config.TowTruckModel), 71)
    if closest ~= 0 and DoesEntityExist(closest) then return closest end
    return nil
end

--[[ Anexa o veículo guinchável mais próximo do flatbed. ]]
function Vehicles.AttachNearest()
    local truck = getOwnTowTruck()
    if not truck then
        lib.notify({ title = 'Guincho', description = 'Você não está com o flatbed.', type = 'error' })
        return
    end
    local pcoords = GetEntityCoords(PlayerPedId())
    local target = GetClosestVehicle(pcoords.x, pcoords.y, pcoords.z, Config.AttachDistance, 0, 71)
    if not target or target == 0 or target == truck then
        lib.notify({ title = 'Guincho', description = 'Nenhum veículo próximo para anexar.', type = 'error' })
        return
    end
    if Animations and Animations.PlayHook then Animations.PlayHook() end

    -- Posiciona o alvo na traseira do flatbed
    AttachEntityToEntity(target, truck, 20,
        0.0, -3.5, 1.0,   -- offset x,y,z
        0.0, 0.0, 0.0,    -- rot
        false, false, false, false, 20, true)
    SetEntityAsMissionEntity(target, true, true)
    attachedEntity = target
    lib.notify({ title = 'Guincho', description = 'Veículo anexado.', type = 'success' })
end

--[[ Desanexa o veículo atualmente acoplado. ]]
function Vehicles.DetachCurrent()
    if not Vehicles.IsAttached() then return end
    if Animations and Animations.PlayHook then Animations.PlayHook() end
    DetachEntity(attachedEntity, true, true)
    -- Reposiciona no chão (1m atrás do flatbed)
    local truck = getOwnTowTruck()
    if truck then
        local off = GetOffsetFromEntityInWorldCoords(truck, 0.0, -6.0, 0.0)
        SetEntityCoords(attachedEntity, off.x, off.y, off.z, false, false, false, false)
    end
    attachedEntity = nil
    lib.notify({ title = 'Guincho', description = 'Veículo desanexado.', type = 'success' })
end
