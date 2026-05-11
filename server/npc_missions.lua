--[[
    server/npc_missions.lua — Spawna carros NPC abandonados para guincheiros
    online sem chamada de player. Respeita caps:
      • máx 1 NPC por jogador online
      • máx Config.NPCMissions.maxConcurrent total
      • despawn após Config.NPCMissions.despawnTime
]]

local QBX = exports.qbx_core

NPCMissions = {}

-- ─────────────────────────────────────────────────────────────────────────────
-- Estado em memória (autoritativo). O DB.npc_pool serve só para auditoria.
-- ─────────────────────────────────────────────────────────────────────────────
NPCMissions.pool = {}  -- [id] = { entity, netid, model, coords, spawned_at, claimed_by, status, dbId }
local nextLocalId = 1

-- ─────────────────────────────────────────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────────────────────────────────────────
local function countAvailable()
    local n = 0
    for _, m in pairs(NPCMissions.pool) do
        if m.status == 'available' then n = n + 1 end
    end
    return n
end

local function countOnlinePlayers()
    return #GetPlayers()
end

--[[ Spawna server-side com CreateVehicleServerSetter (FXServer 6500+).
     Retorna entity, netid ou nil em caso de falha. ]]
local function spawnVehicleServer(model, coords)
    local hash = joaat(model)
    local entity = CreateVehicleServerSetter(hash, 'automobile', coords.x, coords.y, coords.z, coords.w or 0.0)
    if not entity or entity == 0 then return nil end
    -- Aguarda até o entity virar válido (até ~1s)
    local tries = 0
    while not DoesEntityExist(entity) and tries < 20 do
        Wait(50); tries = tries + 1
    end
    if not DoesEntityExist(entity) then return nil end
    -- Trava motor pra simular abandono
    SetVehicleDoorsLocked(entity, 2)
    return entity, NetworkGetNetworkIdFromEntity(entity)
end

--[[ Escolhe um spawn point que não tenha NPC já spawnado próximo. ]]
local function pickSpawnPoint()
    local candidates = {}
    for _, sp in ipairs(Config.NPCSpawnPoints) do
        local taken = false
        for _, m in pairs(NPCMissions.pool) do
            local d = #(vector3(sp.x, sp.y, sp.z) - vector3(m.coords.x, m.coords.y, m.coords.z))
            if d < 25.0 then taken = true; break end
        end
        if not taken then candidates[#candidates+1] = sp end
    end
    if #candidates == 0 then return nil end
    return candidates[math.random(1, #candidates)]
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Spawn de um NPC abandonado
-- ─────────────────────────────────────────────────────────────────────────────
function NPCMissions.SpawnOne()
    -- Caps
    local cap = math.min(Config.NPCMissions.maxConcurrent,
                         Config.NPCMissions.perPlayerCap * countOnlinePlayers())
    if countAvailable() >= cap then return nil end

    local sp = pickSpawnPoint()
    if not sp then return nil end

    local model = Config.NPCVehicleModels[math.random(1, #Config.NPCVehicleModels)]
    local entity, netid = spawnVehicleServer(model, sp)
    if not entity then return nil end

    local id = nextLocalId; nextLocalId = nextLocalId + 1
    local dbId = DB.AddNPC(netid, model, sp)

    NPCMissions.pool[id] = {
        entity     = entity,
        netid      = netid,
        model      = model,
        coords     = sp,
        spawned_at = GetGameTimer(), -- ms — relativo ao uptime do server (consistente em FiveM)
        claimed_by = nil,
        status     = 'available',
        dbId       = dbId,
    }
    if Config.Debug then
        print(('[CFBR Guincho] NPC #%d spawnado (%s) em %.1f, %.1f'):format(id, model, sp.x, sp.y))
    end
    return id
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Despawn (manual ou automático após timeout)
-- ─────────────────────────────────────────────────────────────────────────────
function NPCMissions.Despawn(id, reason)
    local m = NPCMissions.pool[id]
    if not m then return end
    if m.entity and DoesEntityExist(m.entity) then
        DeleteEntity(m.entity)
    end
    if m.dbId then DB.RemoveNPC(m.dbId) end
    NPCMissions.pool[id] = nil
    if Config.Debug then
        print(('[CFBR Guincho] NPC #%d despawnado (%s)'):format(id, reason or 'desconhecido'))
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Atribuir NPC ao guincheiro mais próximo online ocioso
-- ─────────────────────────────────────────────────────────────────────────────
function NPCMissions.OfferToNearestDriver(id)
    local m = NPCMissions.pool[id]
    if not m or m.status ~= 'available' then return end

    local origin = vector3(m.coords.x, m.coords.y, m.coords.z)
    local best, bestDist
    for src, ctx in pairs(Jobs.activeDrivers) do
        if ctx.status == Shared.DriverStatus.ONLINE and not ctx.currentRideId then
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then
                local d = #(GetEntityCoords(ped) - origin)
                if not bestDist or d < bestDist then
                    best, bestDist = src, d
                end
            end
        end
    end
    if not best then return end

    -- Cria ride NPC no banco e oferece ao guincheiro
    local destination = Config.DeliveryPoints[math.random(1, #Config.DeliveryPoints)]
    local destCoords = vector3(destination.coords.x, destination.coords.y, destination.coords.z)
    local distance = Shared.DistanceKm(origin, destCoords)
    local towType = Shared.TowType.LIGHT  -- NPCs spawnados são populares
    local payment = Shared.CalculatePayment(towType, distance, false)

    local driverPlayer = QBX:GetPlayer(best)
    if not driverPlayer then return end
    local rideId = DB.CreateRide({
        driver_citizenid = driverPlayer.PlayerData.citizenid,
        client_citizenid = nil,
        vehicle_plate    = nil,
        vehicle_class    = 'npc',
        tow_type         = towType,
        origin           = origin,
        destination      = destCoords,
        distance_km      = distance,
        payment          = payment,
        is_player_call   = false,
        multiplier_applied = 1,
        status           = Shared.RideStatus.IN_PROGRESS,
    })

    m.status = 'claimed'
    m.claimed_by = driverPlayer.PlayerData.citizenid
    DB.SetNPCStatus(m.dbId, 'claimed', m.claimed_by)

    Jobs.activeDrivers[best].currentRideId = rideId
    Jobs.activeDrivers[best].currentNPCId  = id

    Jobs.SetRideContext(rideId, {
        rideId       = rideId,
        driverSrc    = best,
        driverCid    = driverPlayer.PlayerData.citizenid,
        clientSrc    = nil,
        clientCid    = nil,
        vehicleNetId = m.netid,
        origin       = origin,
        destination  = destCoords,
        destLabel    = destination.label,
        distance     = distance,
        payment      = payment,
        towType      = towType,
        isPlayerCall = false,
        npcId        = id,
    })

    TriggerClientEvent(Shared.Events.NPCMissionStart, best, {
        rideId      = rideId,
        vehicleNet  = m.netid,
        origin      = { x = origin.x, y = origin.y, z = origin.z },
        destination = { x = destCoords.x, y = destCoords.y, z = destCoords.z },
        destLabel   = destination.label,
        distance    = distance,
        payment     = payment,
    })

    -- Notifica via NPWD se disponível
    if exports.npwd then
        pcall(function()
            exports.npwd:createNotification({
                appId = 'GUINCHO',
                title = 'Nova missão NPC',
                content = ('Carro abandonado — R$ %d (%.1f km)'):format(payment, distance),
                duration = 8000,
            }, best)
        end)
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Loop principal — spawna periodicamente e despawna velhos
-- ─────────────────────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        -- Despawn por timeout (usa GetGameTimer pra bater com spawned_at)
        local now = GetGameTimer()
        for id, m in pairs(NPCMissions.pool) do
            if m.status == 'available'
               and (now - m.spawned_at) > Config.NPCMissions.despawnTime then
                NPCMissions.Despawn(id, 'timeout')
            end
        end

        -- Só spawna se houver guincheiros online
        local hasOnlineDriver = false
        for _, ctx in pairs(Jobs.activeDrivers or {}) do
            if ctx.status == Shared.DriverStatus.ONLINE then
                hasOnlineDriver = true; break
            end
        end

        if hasOnlineDriver then
            local newId = NPCMissions.SpawnOne()
            if newId then
                -- Pequeno delay e oferece
                SetTimeout(2000, function() NPCMissions.OfferToNearestDriver(newId) end)
            end
        end

        Wait(Config.NPCMissions.spawnInterval)
    end
end)

-- Limpa pool ao restartar resource
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id, _ in pairs(NPCMissions.pool) do
        NPCMissions.Despawn(id, 'resource stop')
    end
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    DB.PurgeStaleNPCs()
end)
