--[[
    client/main.lua — Bridge entre NPWD/NUI, ox_lib e o servidor.
    Mantém o estado local da corrida atual e atalhos de UI.
]]

local QBX = exports.qbx_core

CFBRGuincho = {}
CFBRGuincho.currentRide = nil   -- Contexto local da corrida (cliente OU guincheiro)
CFBRGuincho.currentOffer = nil  -- Oferta pendente em tela

-- ─────────────────────────────────────────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────────────────────────────────────────
local function notify(title, desc, type_)
    lib.notify({ title = title, description = desc, type = type_ or 'inform' })
end

--[[ Abre um waypoint no GPS de modo seguro. ]]
local function setGps(coords)
    SetNewWaypoint(coords.x + 0.0, coords.y + 0.0)
end

--[[ Permite o cliente escolher um destino no mapa via lib.alertDialog + waypoint manual.
     Retorna vector3 ou nil. ]]
local function pickDestinationOnMap()
    notify('Guincho', 'Marque o destino no mapa (waypoint) e confirme.', 'inform')
    local alert = lib.alertDialog({
        header = 'Selecione o destino',
        content = 'Abra o mapa (M), marque o waypoint e clique em CONFIRMAR.',
        centered = true, cancel = true,
        labels = { confirm = 'CONFIRMAR', cancel = 'Cancelar' },
    })
    if alert ~= 'confirm' then return nil end
    local blip = GetFirstBlipInfoId(8) -- 8 = waypoint
    if not DoesBlipExist(blip) then
        notify('Guincho', 'Você não marcou waypoint.', 'error')
        return nil
    end
    local c = GetBlipInfoIdCoord(blip)
    return vector3(c.x, c.y, c.z)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Comando rápido (debug + atalho)
-- ─────────────────────────────────────────────────────────────────────────────
RegisterCommand('guincho', function()
    CFBRGuincho.OpenMenu()
end, false)

-- ─────────────────────────────────────────────────────────────────────────────
-- Menu principal (fallback se NPWD não estiver carregado)
-- ─────────────────────────────────────────────────────────────────────────────
function CFBRGuincho.OpenMenu()
    local p = QBX:GetPlayerData()
    local isJob = p and p.job and p.job.name == Config.JobName
    if isJob then
        CFBRGuincho.OpenGuincheiroMenu()
    else
        CFBRGuincho.OpenClienteMenu()
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Cliente: solicitar guincho
-- ─────────────────────────────────────────────────────────────────────────────
function CFBRGuincho.OpenClienteMenu()
    lib.registerContext({
        id = 'cfbr_guincho_client',
        title = '🚛 Guincho C&F',
        options = {
            { title = 'Solicitar guincho', description = 'Marque destino no mapa', icon = 'truck',
              onSelect = function() CFBRGuincho.RequestPickup() end },
            { title = 'Cancelar pedido atual', icon = 'xmark',
              onSelect = function()
                  if not CFBRGuincho.currentRide then notify('Guincho','Sem pedidos ativos.','inform'); return end
                  TriggerServerEvent(Shared.Events.CancelPickup, CFBRGuincho.currentRide.rideId)
                  CFBRGuincho.currentRide = nil
                  ClearGpsRoute()
              end },
        },
    })
    lib.showContext('cfbr_guincho_client')
end

function CFBRGuincho.RequestPickup()
    local origin = GetEntityCoords(PlayerPedId())
    local dest = pickDestinationOnMap()
    if not dest then return end

    -- Pega o veículo guinchável mais próximo (se houver) pra calcular tipo
    local towType = Shared.TowType.LIGHT
    local plate, vehicleClass
    local pCoords = origin
    local veh = GetClosestVehicle(pCoords.x, pCoords.y, pCoords.z, 8.0, 0, 71)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        plate = GetVehicleNumberPlateText(veh)
        vehicleClass = GetVehicleClass(veh)
        towType = Shared.GetTowTypeForClass(vehicleClass)
    end

    -- Pede estimativa
    TriggerServerEvent(Shared.Events.GetEstimate, {
        origin = { x = origin.x, y = origin.y, z = origin.z },
        destination = { x = dest.x, y = dest.y, z = dest.z },
        towType = towType,
    })
    -- Aguarda EstimateData (handler abaixo) — usa state simples
    CFBRGuincho._pendingRequest = {
        origin = origin, dest = dest, towType = towType,
        plate = plate, vehicleClass = tostring(vehicleClass or 'unknown'),
    }
end

RegisterNetEvent(Shared.Events.EstimateData, function(data)
    local pending = CFBRGuincho._pendingRequest
    if not pending then return end
    CFBRGuincho._pendingRequest = nil

    local confirm = lib.alertDialog({
        header = 'Confirmar solicitação',
        content = ('Distância: %.1f km\nValor estimado: R$ %d\nGuincheiros online: %d')
            :format(data.distanceKm, data.price, data.onlineDrivers or 0),
        centered = true, cancel = true,
        labels = { confirm = 'SOLICITAR', cancel = 'Cancelar' },
    })
    if confirm ~= 'confirm' then return end

    TriggerServerEvent(Shared.Events.RequestPickup, {
        origin = { x = pending.origin.x, y = pending.origin.y, z = pending.origin.z },
        destination = { x = pending.dest.x, y = pending.dest.y, z = pending.dest.z },
        towType = pending.towType,
        plate = pending.plate,
        vehicleClass = tostring(pending.vehicleClass or 'unknown'),
    })
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Guincheiro: menu principal
-- ─────────────────────────────────────────────────────────────────────────────
function CFBRGuincho.OpenGuincheiroMenu()
    TriggerServerEvent(Shared.Events.GetDashboard)
end

RegisterNetEvent(Shared.Events.DashboardData, function(d)
    if not d.isGuincheiro then
        notify('Guincho', 'Você não é guincheiro.', 'error')
        return
    end
    local statusLabel = (d.status == Shared.DriverStatus.ONLINE) and '🟢 ONLINE'
                       or (d.status == Shared.DriverStatus.BUSY) and '🟠 EM CORRIDA'
                       or '⚪ OFFLINE'

    lib.registerContext({
        id = 'cfbr_guincho_pro',
        title = '🚛 Modo Profissional',
        options = {
            { title = ('Status: %s'):format(statusLabel),
              description = 'Toggle online/offline',
              icon = 'power-off',
              onSelect = function()
                  local next_ = (d.status == Shared.DriverStatus.OFFLINE)
                                and Shared.DriverStatus.ONLINE
                                or  Shared.DriverStatus.OFFLINE
                  TriggerServerEvent(Shared.Events.SetStatus, next_)
              end },
            { title = ('Ganhos hoje: R$ %d'):format(d.today and d.today.total_earnings or 0),
              description = ('%d corridas player + %d NPC'):format(
                  d.today and d.today.player_rides or 0,
                  d.today and d.today.npc_rides or 0),
              icon = 'sack-dollar' },
            { title = ('Avaliação: %.1f ⭐ (%d corridas)'):format(d.ratingAvg or 5.0, d.totalRides or 0),
              icon = 'star' },
            { title = 'Ver histórico (últimas 20)', icon = 'list',
              onSelect = function() CFBRGuincho.ShowHistory(d.history or {}) end },
        },
    })
    lib.showContext('cfbr_guincho_pro')
end)

function CFBRGuincho.ShowHistory(rows)
    local opts = {}
    for _, r in ipairs(rows) do
        local kind = (r.is_player_call == 1 or r.is_player_call == true) and 'PLAYER' or 'NPC'
        opts[#opts+1] = {
            title = ('#%d • R$ %d • %s'):format(r.id, r.payment or 0, kind),
            description = ('%.1f km • %s'):format(r.distance_km or 0, r.status),
        }
    end
    lib.registerContext({ id = 'cfbr_guincho_hist', title = 'Histórico', menu = 'cfbr_guincho_pro', options = opts })
    lib.showContext('cfbr_guincho_hist')
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Recebe oferta de corrida (player call)
-- ─────────────────────────────────────────────────────────────────────────────
RegisterNetEvent(Shared.Events.OfferRide, function(offer)
    CFBRGuincho.currentOffer = offer
    local accept = lib.alertDialog({
        header = '📩 Nova chamada de player!',
        content = ('Cliente: %s\nDistância: %.1f km\nPagamento: R$ %d (10×)\n\nAceitar?')
            :format(offer.clientName or 'Cliente', offer.distance, offer.payment),
        centered = true, cancel = true,
        labels = { confirm = 'ACEITAR', cancel = 'RECUSAR' },
    })
    if accept == 'confirm' then
        TriggerServerEvent(Shared.Events.AcceptRide, offer.rideId)
    else
        TriggerServerEvent(Shared.Events.RefuseRide, offer.rideId)
    end
    CFBRGuincho.currentOffer = nil
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Corrida atribuída ao guincheiro (após aceitar)
-- ─────────────────────────────────────────────────────────────────────────────
RegisterNetEvent(Shared.Events.RideAssigned, function(data)
    CFBRGuincho.currentRide = data
    notify('Guincho', 'Corrida atribuída — siga até a origem.', 'success')
    Blips.MarkPickup(data.origin)
    setGps(data.origin)
end)

-- Missão NPC inicia
RegisterNetEvent(Shared.Events.NPCMissionStart, function(data)
    CFBRGuincho.currentRide = data
    CFBRGuincho.currentRide.isNPC = true
    notify('Guincho', ('Missão NPC: %s — R$ %d'):format(data.destLabel or 'destino', data.payment), 'inform')
    Blips.MarkPickup(data.origin)
    setGps(data.origin)
end)

-- Status updates (cliente)
RegisterNetEvent(Shared.Events.RideStatusUpdate, function(data)
    if data.status == 'driver_on_the_way' then
        notify('Guincho', ('%s está a caminho!'):format(data.driverName or 'Guincheiro'), 'success')
    elseif data.status == 'cancelled_by_client' then
        notify('Guincho', 'Cliente cancelou.', 'inform')
        CFBRGuincho.currentRide = nil
        Blips.ClearAll()
    elseif data.status == 'force_cancelled' then
        notify('Guincho', 'Corrida cancelada (admin).', 'error')
        CFBRGuincho.currentRide = nil
        Blips.ClearAll()
    end
end)

-- Prompt de avaliação para o cliente
RegisterNetEvent(Shared.Events.PromptRating, function(data)
    local input = lib.inputDialog('Avalie o guincheiro', {
        { type = 'slider', label = ('Estrelas para %s'):format(data.driverName or 'Guincheiro'),
          min = 1, max = 5, default = 5, step = 1 },
    })
    if not input or not input[1] then return end
    TriggerServerEvent(Shared.Events.RateRide, data.rideId, input[1])
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- ox_target no caminhão guincho do player (Modo Profissional + attach/detach)
-- ─────────────────────────────────────────────────────────────────────────────
CreateThread(function()
    if not exports.ox_target then return end
    exports.ox_target:addModel(joaat(Config.TowTruckModel), {
        {
            name = 'cfbr_guincho_pro',
            label = 'Modo Profissional',
            icon = 'fa-solid fa-truck-pickup',
            distance = 2.5,
            canInteract = function()
                local p = QBX:GetPlayerData()
                return p and p.job and p.job.name == Config.JobName
            end,
            onSelect = function() CFBRGuincho.OpenGuincheiroMenu() end,
        },
        {
            name = 'cfbr_guincho_attach',
            label = 'Anexar veículo próximo',
            icon = 'fa-solid fa-link',
            distance = 3.0,
            canInteract = function()
                local p = QBX:GetPlayerData()
                return p and p.job and p.job.name == Config.JobName
                       and CFBRGuincho.currentRide ~= nil
                       and not Vehicles.IsAttached()
            end,
            onSelect = function() Vehicles.AttachNearest() end,
        },
        {
            name = 'cfbr_guincho_detach',
            label = 'Desanexar veículo',
            icon = 'fa-solid fa-link-slash',
            distance = 3.0,
            canInteract = function() return Vehicles.IsAttached() end,
            onSelect = function() Vehicles.DetachCurrent() end,
        },
    })
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Loop leve: detecta entrega
-- ─────────────────────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        local wait = 2000
        local ride = CFBRGuincho.currentRide
        if ride and ride.destination and Vehicles.IsAttached() then
            local pcoords = GetEntityCoords(PlayerPedId())
            local dest = vector3(ride.destination.x, ride.destination.y, ride.destination.z)
            if #(pcoords - dest) < Config.DeliveryDistance then
                -- Pede confirmação de entrega
                wait = 5000
                local conf = lib.alertDialog({
                    header = 'Entregar veículo aqui?',
                    content = 'Você está no destino. Desanexar e finalizar?',
                    centered = true, cancel = true,
                    labels = { confirm = 'ENTREGAR', cancel = 'Ainda não' },
                })
                if conf == 'confirm' then
                    Vehicles.DetachCurrent()
                    TriggerServerEvent(Shared.Events.CompleteRide, ride.rideId,
                        { x = pcoords.x, y = pcoords.y, z = pcoords.z })
                    CFBRGuincho.currentRide = nil
                    Blips.ClearAll()
                end
            else
                -- Atualiza GPS para destino se já anexou (rota de entrega)
                setGps(dest)
                Blips.MarkDelivery(ride.destination)
            end
        end
        Wait(wait)
    end
end)
