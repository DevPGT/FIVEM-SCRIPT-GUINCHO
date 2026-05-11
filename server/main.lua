--[[
    server/main.lua — Bootstrap, registros de eventos NetEvent e exports.
    Comentários em PT-BR.
]]

local QBX = exports.qbx_core

-- ─────────────────────────────────────────────────────────────────────────────
-- NetEvents (entradas do client) — todas validam o source e o player.
-- ─────────────────────────────────────────────────────────────────────────────
RegisterNetEvent(Shared.Events.RequestPickup, function(payload)
    Jobs.RequestPickup(source, payload)
end)

RegisterNetEvent(Shared.Events.CancelPickup, function(rideId)
    Jobs.CancelPickup(source, tonumber(rideId))
end)

RegisterNetEvent(Shared.Events.SetStatus, function(status)
    local ok, err = Jobs.SetStatus(source, status)
    if not ok then
        TriggerClientEvent('ox_lib:notify', source, {
            title = 'Guincho', description = err or 'erro', type = 'error',
        })
    end
end)

RegisterNetEvent(Shared.Events.AcceptRide, function(rideId)
    Jobs.AcceptRide(source, tonumber(rideId))
end)

RegisterNetEvent(Shared.Events.RefuseRide, function(rideId)
    Jobs.RefuseRide(source, tonumber(rideId))
end)

RegisterNetEvent(Shared.Events.CompleteRide, function(rideId, deliveredCoords)
    if type(deliveredCoords) ~= 'table' then return end
    Jobs.CompleteRide(source, tonumber(rideId), deliveredCoords)
end)

RegisterNetEvent(Shared.Events.RateRide, function(rideId, rating)
    Jobs.RateRide(source, tonumber(rideId), tonumber(rating))
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Dashboard (perfil guincheiro)
-- ─────────────────────────────────────────────────────────────────────────────
RegisterNetEvent(Shared.Events.GetDashboard, function()
    local src = source
    local p = QBX:GetPlayer(src)
    if not p then return end
    local cid = p.PlayerData.citizenid
    local d = DB.GetDriver(cid) or { rating_avg = 5.0, total_rides = 0, total_earnings = 0 }
    local stats = DB.GetTodayDriverStats(cid) or { total_earnings = 0, player_rides = 0, npc_rides = 0 }
    local hist = DB.GetDriverHistory(cid, 20)
    local ctx = Jobs.activeDrivers[src]

    TriggerClientEvent(Shared.Events.DashboardData, src, {
        isGuincheiro = (p.PlayerData.job.name == Config.JobName),
        grade        = p.PlayerData.job.grade and p.PlayerData.job.grade.level or 0,
        status       = ctx and ctx.status or Shared.DriverStatus.OFFLINE,
        ratingAvg    = d.rating_avg or 5.0,
        totalRides   = d.total_rides or 0,
        today        = stats,
        history      = hist,
    })
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Estimativa (cliente solicita ANTES de confirmar)
-- ─────────────────────────────────────────────────────────────────────────────
RegisterNetEvent(Shared.Events.GetEstimate, function(payload)
    local src = source
    if type(payload) ~= 'table' or type(payload.origin) ~= 'table' or type(payload.destination) ~= 'table' then
        return
    end
    local origin = vector3(payload.origin.x + 0.0, payload.origin.y + 0.0, payload.origin.z + 0.0)
    local dest   = vector3(payload.destination.x + 0.0, payload.destination.y + 0.0, payload.destination.z + 0.0)
    local towType = payload.towType or Shared.TowType.LIGHT
    local distance = Shared.DistanceKm(origin, dest)
    local price    = Shared.CalculatePayment(towType, distance, false)

    -- Conta guincheiros online
    local onlineCount = 0
    local nearestEta  = nil
    for _, ctx in pairs(Jobs.activeDrivers) do
        if ctx.status == Shared.DriverStatus.ONLINE then
            onlineCount = onlineCount + 1
        end
    end

    TriggerClientEvent(Shared.Events.EstimateData, src, {
        distanceKm = distance,
        price      = price,
        onlineDrivers = onlineCount,
        nearestEta = nearestEta,
    })
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Exports
-- ─────────────────────────────────────────────────────────────────────────────
exports('isPlayerOnline', function(citizenid)
    for _, ctx in pairs(Jobs.activeDrivers) do
        if ctx.citizenid == citizenid then return true end
    end
    return false
end)

exports('getActiveDrivers', function()
    local out = {}
    for src, ctx in pairs(Jobs.activeDrivers) do
        out[#out+1] = {
            src = src, citizenid = ctx.citizenid,
            status = ctx.status, grade = ctx.grade,
            currentRideId = ctx.currentRideId,
        }
    end
    return out
end)

exports('forceCancelRide', function(rideId)
    local ride = Jobs.activeRides[rideId]
    if not ride then return false end
    DB.UpdateRideStatus(rideId, Shared.RideStatus.CANCELLED, true)
    if ride.driverSrc then
        local ctx = Jobs.activeDrivers[ride.driverSrc]
        if ctx then
            ctx.currentRideId = nil
            ctx.status = Shared.DriverStatus.ONLINE
            DB.SetDriverStatus(ctx.citizenid, Shared.DriverStatus.ONLINE)
        end
        TriggerClientEvent(Shared.Events.RideStatusUpdate, ride.driverSrc, {
            rideId = rideId, status = 'force_cancelled',
        })
    end
    if ride.clientSrc then
        TriggerClientEvent(Shared.Events.RideStatusUpdate, ride.clientSrc, {
            rideId = rideId, status = 'force_cancelled',
        })
    end
    Jobs.activeRides[rideId] = nil
    return true
end)

-- ─────────────────────────────────────────────────────────────────────────────
-- Comandos admin (sempre via IsPlayerAceAllowed)
-- ─────────────────────────────────────────────────────────────────────────────

RegisterCommand('guincho_cancel', function(src, args)
    if src ~= 0 and not IsPlayerAceAllowed(tostring(src), 'cfbr.admin') then return end
    local rideId = tonumber(args[1])
    if not rideId then return end
    exports[GetCurrentResourceName()]:forceCancelRide(rideId)
    print(('[CFBR Guincho] Admin cancelou corrida #%d'):format(rideId))
end, true)

RegisterCommand('guincho_drivers', function(src)
    if src ~= 0 and not IsPlayerAceAllowed(tostring(src), 'cfbr.admin') then return end
    local list = exports[GetCurrentResourceName()]:getActiveDrivers()
    print(('[CFBR Guincho] %d guincheiros ativos'):format(#list))
    for _, d in ipairs(list) do
        print(('  src=%s cid=%s status=%s ride=%s'):format(
            d.src, d.citizenid, d.status, tostring(d.currentRideId)
        ))
    end
end, true)

RegisterCommand('guincho_spawn_npc', function(src)
    if src ~= 0 and not IsPlayerAceAllowed(tostring(src), 'cfbr.admin') then return end
    local id = NPCMissions.SpawnOne()
    print(('[CFBR Guincho] Admin forçou spawn NPC: %s'):format(tostring(id)))
end, true)

print('^2[CFBR Guincho]^7 Sistema iniciado — Decreto Nº 014 carregado. 🚛')
