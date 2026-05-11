--[[
    server/jobs.lua — Sistema de fila e matching player↔guincheiro.
    Mantém o estado em memória de:
      • activeDrivers : motoristas online com sua posição/status/corrida atual
      • activeRides   : corridas pending/in_progress

    Fluxo de chamada de player:
      1. Cliente chama → CreateRide pending
      2. Busca top N guincheiros mais próximos (ordenado por distância)
      3. Notifica candidato 1; aguarda accept/refuse/timeout (30s)
      4. Se aceitou → atribui ride; se não → próximo candidato
      5. Após 3 rodadas sem aceite → fallback NPC oficial
]]

local QBX = exports.qbx_core

Jobs = {}
Jobs.activeDrivers = {}  -- [src] = { citizenid, status, grade, currentRideId, currentNPCId, refuseStreak }
Jobs.activeRides   = {}  -- [rideId] = ride context (vide SetRideContext)

local pendingOffers = {} -- [rideId] = { tries, candidates = {src}, timer }

-- ─────────────────────────────────────────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────────────────────────────────────────
local function isGuincheiro(player)
    return player and player.PlayerData and player.PlayerData.job
       and player.PlayerData.job.name == Config.JobName
end

function Jobs.SetRideContext(rideId, ctx)
    Jobs.activeRides[rideId] = ctx
end

function Jobs.GetRide(rideId) return Jobs.activeRides[rideId] end

-- Calcula distância (em metros) entre src e ponto
local function distSrcTo(src, target)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return math.huge end
    return #(GetEntityCoords(ped) - target)
end

-- Lista guincheiros candidatos ordenados por distância
local function findCandidates(origin, excludeSrc)
    local list = {}
    for src, ctx in pairs(Jobs.activeDrivers) do
        if src ~= excludeSrc
           and ctx.status == Shared.DriverStatus.ONLINE
           and not ctx.currentRideId
           and (ctx.grade or 0) >= Config.MinGradeForPlayerCalls then
            local d = distSrcTo(src, origin)
            if d <= Config.PlayerCall.searchRadius then
                list[#list+1] = { src = src, dist = d, refuseStreak = ctx.refuseStreak or 0 }
            end
        end
    end
    -- Ordena: quem tem refuseStreak alto vai pro fim; depois por distância
    table.sort(list, function(a, b)
        if a.refuseStreak ~= b.refuseStreak then
            return a.refuseStreak < b.refuseStreak
        end
        return a.dist < b.dist
    end)
    return list
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Status do guincheiro
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.SetStatus(src, status)
    local p = QBX:GetPlayer(src)
    if not p or not isGuincheiro(p) then return false, 'job inválido' end
    if status ~= Shared.DriverStatus.ONLINE and status ~= Shared.DriverStatus.OFFLINE then
        return false, 'status inválido'
    end
    local cid = p.PlayerData.citizenid
    DB.UpsertDriver(cid, p.PlayerData.job.grade.level)
    DB.SetDriverStatus(cid, status)

    if status == Shared.DriverStatus.ONLINE then
        Jobs.activeDrivers[src] = Jobs.activeDrivers[src] or {}
        Jobs.activeDrivers[src].citizenid    = cid
        Jobs.activeDrivers[src].status       = Shared.DriverStatus.ONLINE
        Jobs.activeDrivers[src].grade        = p.PlayerData.job.grade.level
        Jobs.activeDrivers[src].refuseStreak = Jobs.activeDrivers[src].refuseStreak or 0
    else
        -- Se estava em missão NPC, cancela a missão (sem pagamento)
        local ctx = Jobs.activeDrivers[src]
        if ctx and ctx.currentRideId and ctx.currentNPCId then
            local rideCtx = Jobs.activeRides[ctx.currentRideId]
            if rideCtx and not rideCtx.isPlayerCall then
                DB.UpdateRideStatus(ctx.currentRideId, Shared.RideStatus.CANCELLED, true)
                NPCMissions.Despawn(ctx.currentNPCId, 'driver offline')
                Jobs.activeRides[ctx.currentRideId] = nil
            end
        end
        Jobs.activeDrivers[src] = nil
    end
    return true
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Cliente solicita guincho
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.RequestPickup(src, payload)
    local p = QBX:GetPlayer(src)
    if not p then return end
    -- Validação server-side de payload
    if type(payload) ~= 'table'
       or type(payload.origin) ~= 'table'
       or type(payload.destination) ~= 'table' then
        return
    end

    local origin = vector3(payload.origin.x + 0.0, payload.origin.y + 0.0, payload.origin.z + 0.0)
    local dest   = vector3(payload.destination.x + 0.0, payload.destination.y + 0.0, payload.destination.z + 0.0)

    -- Anti-trust: valida origem real do cliente (até 50m de margem)
    local realCoords = GetEntityCoords(GetPlayerPed(src))
    if #(realCoords - origin) > 50.0 then
        TriggerClientEvent('ox_lib:notify', src, {
            title = 'Guincho', description = 'Sua localização não bate.', type = 'error',
        })
        return
    end

    local towType  = payload.towType or Shared.TowType.LIGHT
    local distance = Shared.DistanceKm(origin, dest)
    local clientCharge = Shared.CalculatePayment(towType, distance, false)

    -- Verifica saldo (banco + cash)
    local funds = (p.PlayerData.money.bank or 0) + (p.PlayerData.money.cash or 0)
    if funds < clientCharge then
        TriggerClientEvent('ox_lib:notify', src, {
            title = 'Guincho',
            description = ('Saldo insuficiente — necessário R$ %d'):format(clientCharge),
            type = 'error',
        })
        return
    end

    local rideId = DB.CreateRide({
        driver_citizenid = nil,
        client_citizenid = p.PlayerData.citizenid,
        vehicle_plate    = payload.plate,
        vehicle_class    = payload.vehicleClass or 'unknown',
        tow_type         = towType,
        origin           = origin,
        destination      = dest,
        distance_km      = distance,
        payment          = clientCharge,  -- valor cobrado do cliente (1×)
        is_player_call   = true,
        multiplier_applied = Config.PlayerMultiplier,
        status           = Shared.RideStatus.PENDING,
    })

    Jobs.SetRideContext(rideId, {
        rideId       = rideId,
        clientSrc    = src,
        clientCid    = p.PlayerData.citizenid,
        clientName   = (p.PlayerData.charinfo.firstname or '') .. ' ' .. (p.PlayerData.charinfo.lastname or ''),
        origin       = origin,
        destination  = dest,
        distance     = distance,
        clientCharge = clientCharge,
        towType      = towType,
        plate        = payload.plate,
        isPlayerCall = true,
    })

    TriggerClientEvent('ox_lib:notify', src, {
        title = 'Guincho', description = 'Procurando guincheiros...', type = 'inform',
    })

    pendingOffers[rideId] = { tries = 0, contacted = {} }
    Jobs.OfferToNextCandidate(rideId)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Oferece a corrida ao próximo candidato (loop com retries)
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.OfferToNextCandidate(rideId)
    local ride = Jobs.activeRides[rideId]
    local off  = pendingOffers[rideId]
    if not ride or not off then return end

    if off.tries >= Config.PlayerCall.maxRetries then
        -- Fallback: NPC oficial assume — completa "automaticamente"
        Jobs.FallbackToOfficialNPC(rideId)
        return
    end
    off.tries = off.tries + 1

    local candidates = findCandidates(ride.origin)
    -- Filtra quem já foi contactado nesta chamada
    local fresh = {}
    for _, c in ipairs(candidates) do
        if not off.contacted[c.src] then fresh[#fresh+1] = c end
    end
    if #fresh == 0 then
        -- Espera 5s e tenta de novo (talvez alguém entre online)
        SetTimeout(5000, function() Jobs.OfferToNextCandidate(rideId) end)
        return
    end

    -- Notifica até candidateLimit nessa rodada
    local picks = {}
    for i = 1, math.min(Config.PlayerCall.candidateLimit, #fresh) do
        picks[#picks+1] = fresh[i]
        off.contacted[fresh[i].src] = true
    end
    off.currentCandidates = {}
    for _, c in ipairs(picks) do off.currentCandidates[c.src] = true end

    for _, c in ipairs(picks) do
        TriggerClientEvent(Shared.Events.OfferRide, c.src, {
            rideId      = rideId,
            clientName  = ride.clientName,
            origin      = { x = ride.origin.x, y = ride.origin.y, z = ride.origin.z },
            destination = { x = ride.destination.x, y = ride.destination.y, z = ride.destination.z },
            distance    = ride.distance,
            payment     = Shared.CalculatePayment(ride.towType, ride.distance, true), -- 10×
            timeout     = Config.PlayerCall.acceptTimeout,
        })
        if exports.npwd then
            pcall(function()
                exports.npwd:createNotification({
                    appId = 'GUINCHO',
                    title = 'Nova chamada!',
                    content = ('Cliente %s — R$ %d'):format(
                        ride.clientName,
                        Shared.CalculatePayment(ride.towType, ride.distance, true)
                    ),
                    duration = Config.PlayerCall.acceptTimeout * 1000,
                }, c.src)
            end)
        end
    end

    -- Timeout: se ninguém aceitou, próximo round
    SetTimeout(Config.PlayerCall.acceptTimeout * 1000, function()
        local stillPending = pendingOffers[rideId]
        local r = Jobs.activeRides[rideId]
        if not stillPending or not r or r.driverSrc then return end
        -- Penaliza quem não respondeu
        for src, _ in pairs(stillPending.currentCandidates or {}) do
            local ctx = Jobs.activeDrivers[src]
            if ctx then
                ctx.refuseStreak = (ctx.refuseStreak or 0) + 1
            end
        end
        Jobs.OfferToNextCandidate(rideId)
    end)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Guincheiro aceita
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.AcceptRide(src, rideId)
    local ride = Jobs.activeRides[rideId]
    local off  = pendingOffers[rideId]
    if not ride or ride.driverSrc then return end  -- já tem motorista
    if not off or not off.currentCandidates or not off.currentCandidates[src] then
        return  -- não foi convidado ou rodada já passou
    end
    local p = QBX:GetPlayer(src)
    if not p or not isGuincheiro(p) then return end
    if (p.PlayerData.job.grade.level or 0) < Config.MinGradeForPlayerCalls then return end

    local ctx = Jobs.activeDrivers[src]
    if not ctx or ctx.status ~= Shared.DriverStatus.ONLINE then return end

    -- Se o guincheiro já estava em missão NPC, cancela com pagamento parcial
    if ctx.currentRideId and ctx.currentNPCId then
        local prev = Jobs.activeRides[ctx.currentRideId]
        if prev and not prev.isPlayerCall then
            local partial = math.ceil((prev.payment or 0) * Config.NPCMissions.abortPaymentPercent)
            Payments.PayNPCMission(src, ctx.citizenid, partial, 'guincho-npc-abortado')
            DB.UpdateRideStatus(ctx.currentRideId, Shared.RideStatus.CANCELLED, true)
            NPCMissions.Despawn(ctx.currentNPCId, 'aceitou chamada player')
            Jobs.activeRides[ctx.currentRideId] = nil
        end
    end

    -- Atribui
    ride.driverSrc = src
    ride.driverCid = ctx.citizenid
    ctx.currentRideId = rideId
    ctx.currentNPCId  = nil
    ctx.refuseStreak  = 0
    ctx.status        = Shared.DriverStatus.BUSY
    DB.SetDriverStatus(ctx.citizenid, Shared.DriverStatus.BUSY)
    DB.SetRideDriver(rideId, ctx.citizenid)
    DB.UpdateRideStatus(rideId, Shared.RideStatus.IN_PROGRESS)

    pendingOffers[rideId] = nil

    -- Notifica guincheiro e cliente
    TriggerClientEvent(Shared.Events.RideAssigned, src, {
        rideId      = rideId,
        origin      = { x = ride.origin.x, y = ride.origin.y, z = ride.origin.z },
        destination = { x = ride.destination.x, y = ride.destination.y, z = ride.destination.z },
        distance    = ride.distance,
        plate       = ride.plate,
        clientName  = ride.clientName,
        isPlayerCall = true,
    })
    if ride.clientSrc then
        TriggerClientEvent(Shared.Events.RideStatusUpdate, ride.clientSrc, {
            rideId = rideId,
            status = 'driver_on_the_way',
            driverName = ((p.PlayerData.charinfo.firstname or '') .. ' ' .. (p.PlayerData.charinfo.lastname or '')),
        })
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Guincheiro recusa explicitamente
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.RefuseRide(src, rideId)
    local ctx = Jobs.activeDrivers[src]
    if ctx then ctx.refuseStreak = (ctx.refuseStreak or 0) + 1 end
    local off = pendingOffers[rideId]
    if off and off.currentCandidates then
        off.currentCandidates[src] = nil
        -- Se todos da rodada recusaram, tenta próximo round imediatamente
        if next(off.currentCandidates) == nil then
            Jobs.OfferToNextCandidate(rideId)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Cliente cancela
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.CancelPickup(src, rideId)
    local ride = Jobs.activeRides[rideId]
    if not ride or ride.clientSrc ~= src then return end

    -- Se já tem motorista atribuído, cobra taxa de cancelamento
    if ride.driverSrc then
        Payments.ChargeCancelFee(src)
        TriggerClientEvent(Shared.Events.RideStatusUpdate, ride.driverSrc, {
            rideId = rideId, status = 'cancelled_by_client',
        })
        local ctx = Jobs.activeDrivers[ride.driverSrc]
        if ctx then
            ctx.currentRideId = nil
            ctx.status = Shared.DriverStatus.ONLINE
            DB.SetDriverStatus(ctx.citizenid, Shared.DriverStatus.ONLINE)
        end
    end

    DB.UpdateRideStatus(rideId, Shared.RideStatus.CANCELLED, true)
    Jobs.activeRides[rideId] = nil
    pendingOffers[rideId] = nil

    TriggerClientEvent('ox_lib:notify', src, {
        title = 'Guincho', description = 'Pedido cancelado.', type = 'inform',
    })
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Conclui corrida (chamado quando cliente é entregue OU NPC entregue)
-- O client envia coords reais; aqui validamos contra o destino registrado.
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.CompleteRide(src, rideId, deliveredCoords)
    local ride = Jobs.activeRides[rideId]
    if not ride or ride.driverSrc ~= src then return end

    -- Validação anti-trust: coords devem estar próximas do destino
    local dc = vector3(deliveredCoords.x + 0.0, deliveredCoords.y + 0.0, deliveredCoords.z + 0.0)
    if #(dc - ride.destination) > Config.DeliveryDistance + 5.0 then
        TriggerClientEvent('ox_lib:notify', src, {
            title = 'Guincho', description = 'Você não está no destino!', type = 'error',
        })
        return
    end

    if ride.isPlayerCall then
        local ok, charged, paid = Payments.PayPlayerRide(
            ride.clientSrc, ride.clientCid, src, ride.driverCid, ride.distance, ride.towType
        )
        if not ok then
            TriggerClientEvent('ox_lib:notify', src, {
                title = 'Guincho', description = 'Cliente sem saldo — cobrança falhou.', type = 'error',
            })
            return
        end
        TriggerClientEvent('ox_lib:notify', src, {
            title = 'Guincho', description = ('R$ %d depositados (10× anti-NPC).'):format(paid), type = 'success',
        })
        if ride.clientSrc then
            TriggerClientEvent('ox_lib:notify', ride.clientSrc, {
                title = 'Guincho', description = ('Entrega concluída — R$ %d debitado.'):format(charged), type = 'success',
            })
            -- Prompt de avaliação
            TriggerClientEvent(Shared.Events.PromptRating, ride.clientSrc, {
                rideId = rideId, driverName = ride.driverName or 'Guincheiro',
                timeoutSec = Config.RatingPromptTime,
            })
        end
    else
        -- Missão NPC concluída
        Payments.PayNPCMission(src, ride.driverCid, ride.payment, 'guincho-npc-completa')
        TriggerClientEvent('ox_lib:notify', src, {
            title = 'Guincho', description = ('Missão NPC concluída — R$ %d.'):format(ride.payment), type = 'success',
        })
        if ride.npcId then NPCMissions.Despawn(ride.npcId, 'completed') end
    end

    DB.UpdateRideStatus(rideId, Shared.RideStatus.COMPLETED, true)
    local ctx = Jobs.activeDrivers[src]
    if ctx then
        ctx.currentRideId = nil
        ctx.currentNPCId  = nil
        ctx.status = Shared.DriverStatus.ONLINE
        DB.SetDriverStatus(ctx.citizenid, Shared.DriverStatus.ONLINE)
    end
    Jobs.activeRides[rideId] = nil
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Avaliação do cliente
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.RateRide(src, rideId, rating)
    if type(rating) ~= 'number' then return end
    rating = math.floor(rating)
    if rating < 1 or rating > 5 then return end

    -- Valida que o src é mesmo o cliente da corrida
    local row = DB.GetRide(rideId)
    if not row then return end
    local p = QBX:GetPlayer(src)
    if not p or p.PlayerData.citizenid ~= row.client_citizenid then return end
    if row.rating ~= nil then return end  -- já avaliada

    DB.SetRideRating(rideId, rating)
    if row.driver_citizenid then
        DB.ApplyRating(row.driver_citizenid, rating)
    end
    TriggerClientEvent('ox_lib:notify', src, {
        title = 'Guincho', description = 'Obrigado pela avaliação!', type = 'success',
    })
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Fallback: NPC oficial assume (após 3 rodadas sem aceite)
-- "Resolve" automaticamente a chamada — sem cobrança, sem pagamento.
-- O cliente recebe notificação e o pedido é arquivado como cancelado.
-- ─────────────────────────────────────────────────────────────────────────────
function Jobs.FallbackToOfficialNPC(rideId)
    local ride = Jobs.activeRides[rideId]
    if not ride then return end
    if ride.clientSrc then
        TriggerClientEvent('ox_lib:notify', ride.clientSrc, {
            title = 'Guincho',
            description = 'Nenhum guincheiro disponível — NPC oficial está a caminho.',
            type = 'inform',
        })
    end
    DB.UpdateRideStatus(rideId, Shared.RideStatus.CANCELLED, true)
    Jobs.activeRides[rideId] = nil
    pendingOffers[rideId]    = nil
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Cleanup ao desconectar
-- ─────────────────────────────────────────────────────────────────────────────
AddEventHandler('playerDropped', function()
    local src = source
    local ctx = Jobs.activeDrivers[src]
    if not ctx then return end
    -- Cancela missões em curso
    if ctx.currentRideId then
        local ride = Jobs.activeRides[ctx.currentRideId]
        if ride then
            DB.UpdateRideStatus(ctx.currentRideId, Shared.RideStatus.CANCELLED, true)
            if ride.npcId then NPCMissions.Despawn(ride.npcId, 'driver dropped') end
            Jobs.activeRides[ctx.currentRideId] = nil
        end
    end
    DB.SetDriverStatus(ctx.citizenid, Shared.DriverStatus.OFFLINE)
    Jobs.activeDrivers[src] = nil
end)
