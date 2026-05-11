--[[
    client/blips.lua — Blips de origem (pickup) e destino (delivery).
]]

Blips = {}

local pickupBlip, deliveryBlip

local function clear(b)
    if b and DoesBlipExist(b) then RemoveBlip(b) end
end

function Blips.MarkPickup(coords)
    clear(pickupBlip)
    pickupBlip = AddBlipForCoord(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0)
    SetBlipSprite(pickupBlip, 477)   -- caminhão guincho
    SetBlipColour(pickupBlip, 17)    -- laranja
    SetBlipScale(pickupBlip, 0.9)
    SetBlipAsShortRange(pickupBlip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Guincho — Pickup')
    EndTextCommandSetBlipName(pickupBlip)
end

function Blips.MarkDelivery(coords)
    clear(deliveryBlip)
    deliveryBlip = AddBlipForCoord(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0)
    SetBlipSprite(deliveryBlip, 446) -- bandeira de chegada
    SetBlipColour(deliveryBlip, 17)
    SetBlipScale(deliveryBlip, 0.9)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Guincho — Entrega')
    EndTextCommandSetBlipName(deliveryBlip)
end

function Blips.ClearAll()
    clear(pickupBlip);   pickupBlip = nil
    clear(deliveryBlip); deliveryBlip = nil
    ClearGpsRoute()
end
