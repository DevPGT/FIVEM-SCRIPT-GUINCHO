--[[
    shared/shared.lua — Constantes compartilhadas entre client e server.
    Comentários em PT-BR.
]]

Shared = {}

-- ─────────────────────────────────────────────────────────────────────────────
-- Status de motorista
-- ─────────────────────────────────────────────────────────────────────────────
Shared.DriverStatus = {
    OFFLINE = 'offline',
    ONLINE  = 'online',
    BUSY    = 'busy',
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Status de corrida (bate com ENUM do banco)
-- ─────────────────────────────────────────────────────────────────────────────
Shared.RideStatus = {
    PENDING     = 'pending',
    IN_PROGRESS = 'in_progress',
    COMPLETED   = 'completed',
    CANCELLED   = 'cancelled',
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Tipo de guincho — usado para preço por km
-- ─────────────────────────────────────────────────────────────────────────────
Shared.TowType = {
    LIGHT  = 'light',
    MEDIUM = 'medium',
    HEAVY  = 'heavy',
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Eventos (use sempre estas constantes para evitar typos)
-- ─────────────────────────────────────────────────────────────────────────────
Shared.Events = {
    -- Cliente → Server
    RequestPickup    = 'cfbr_guincho:server:requestPickup',
    CancelPickup     = 'cfbr_guincho:server:cancelPickup',
    SetStatus        = 'cfbr_guincho:server:setStatus',
    AcceptRide       = 'cfbr_guincho:server:acceptRide',
    RefuseRide       = 'cfbr_guincho:server:refuseRide',
    AttachVehicle    = 'cfbr_guincho:server:attachVehicle',
    DetachVehicle    = 'cfbr_guincho:server:detachVehicle',
    CompleteRide     = 'cfbr_guincho:server:completeRide',
    RateRide         = 'cfbr_guincho:server:rateRide',
    GetDashboard     = 'cfbr_guincho:server:getDashboard',
    GetEstimate      = 'cfbr_guincho:server:getEstimate',

    -- Server → Cliente
    OfferRide        = 'cfbr_guincho:client:offerRide',
    RideAssigned     = 'cfbr_guincho:client:rideAssigned',
    RideStatusUpdate = 'cfbr_guincho:client:rideStatusUpdate',
    NPCMissionStart  = 'cfbr_guincho:client:npcMissionStart',
    NPCMissionEnd    = 'cfbr_guincho:client:npcMissionEnd',
    PromptRating     = 'cfbr_guincho:client:promptRating',
    DashboardData    = 'cfbr_guincho:client:dashboardData',
    EstimateData     = 'cfbr_guincho:client:estimateData',
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Mapeamento Classe Nativa GTA (GetVehicleClass) → tipo de guincho
-- Classes: 0 Compacts, 1 Sedans, 2 SUVs, 3 Coupes, 4 Muscle, 5 SportsClassics,
-- 6 Sports, 7 Super, 8 Motorcycles, 9 Off-road, 10 Industrial, 11 Utility,
-- 12 Vans, 13 Cycles, 14 Boats, 15 Helicopters, 16 Planes, 17 Service,
-- 18 Emergency, 19 Military, 20 Commercial, 21 Trains.
-- ─────────────────────────────────────────────────────────────────────────────
function Shared.GetTowTypeForClass(class)
    if class == nil then return Shared.TowType.LIGHT end
    -- Pesados: industrial, utility, commercial, military, super (exóticos premium)
    if class == 7 or class == 10 or class == 11 or class == 19 or class == 20 then
        return Shared.TowType.HEAVY
    end
    -- Médios: SUV, off-road, vans
    if class == 2 or class == 9 or class == 12 then
        return Shared.TowType.MEDIUM
    end
    -- Resto = leve (compactos, sedans, esportivos comuns, motos, etc.)
    return Shared.TowType.LIGHT
end

-- Calcula distância 2D em km entre duas vector3 (ou tabelas com x,y)
function Shared.DistanceKm(a, b)
    local dx = (a.x - b.x)
    local dy = (a.y - b.y)
    return math.sqrt(dx * dx + dy * dy) / 1000.0
end

-- Calcula o pagamento de uma corrida (R$ inteiro)
function Shared.CalculatePayment(towType, distanceKm, isPlayerCall)
    local pricePerKm = Config.Prices[towType] or Config.Prices.light
    local mult = isPlayerCall and Config.PlayerMultiplier or 1
    local raw = pricePerKm * distanceKm * mult
    -- Mínimo de R$ 10 por corrida — não dignifica receber R$ 1,30
    return math.max(10, math.ceil(raw))
end
