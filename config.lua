--[[
    config.lua — Centraliza TODOS os valores ajustáveis do sistema.
    Conforme padrões CFBR, nada deve ficar hardcoded fora deste arquivo.
]]

Config = {}

-- ─────────────────────────────────────────────────────────────────────────────
-- Job
-- ─────────────────────────────────────────────────────────────────────────────
Config.JobName = 'guincheiro'

-- Grades do job (tem que bater com o que está cadastrado no qbx_core/shared/jobs)
Config.Grades = {
    aspirante = 0,  -- Apenas missões NPC
    padrao    = 1,  -- NPC + chamadas player
    veterano  = 2,  -- Prioridade na fila + desconto aluguel
    master    = 3,  -- Pode abrir empresa (pós-beta)
}

-- Grade mínima necessária para receber chamadas de player
Config.MinGradeForPlayerCalls = Config.Grades.padrao

-- ─────────────────────────────────────────────────────────────────────────────
-- Preços (R$/km base — para missões NPC)
-- O multiplier 10× é aplicado APENAS quando a chamada vem de um player.
-- ─────────────────────────────────────────────────────────────────────────────
Config.Prices = {
    light  = 5,   -- R$/km — guincho leve (carros populares)
    medium = 7,   -- R$/km — guincho médio (SUV, picape)
    heavy  = 12,  -- R$/km — guincho pesado (truck, exótico)
}

-- Multiplicador anti-NPC (Decreto Nº 008 — irrevogável)
Config.PlayerMultiplier = 10

-- Taxa simbólica de cancelamento pago pelo cliente (R$ fixo)
Config.CancelFee = 50

-- ─────────────────────────────────────────────────────────────────────────────
-- Missões NPC (carros abandonados)
-- ─────────────────────────────────────────────────────────────────────────────
Config.NPCMissions = {
    maxConcurrent = 10,             -- Cap absoluto de NPCs ativos no servidor
    perPlayerCap  = 1,              -- 1 NPC por jogador online
    despawnTime   = 30 * 60 * 1000, -- 30 min em ms — auto-despawn
    spawnRadius   = 500.0,          -- Raio (m) ao redor do guincheiro pra buscar local
    minSpawnDist  = 80.0,           -- Distância mínima do guincheiro
    spawnInterval = 60 * 1000,      -- Intervalo do loop de spawn (ms)
    -- Pagamento parcial se a missão NPC for abortada porque player aceitou chamada
    abortPaymentPercent = 0.5,
}

-- Modelos de carros usáveis para missão NPC (popular / leve por padrão)
Config.NPCVehicleModels = {
    'blista', 'panto', 'rhapsody', 'dilettante', 'asea', 'premier',
    'futo', 'kanjo', 'prairie', 'stratum',
}

-- Spawn points sugeridos (postos, calçadas, lotes vazios, beirada de estrada).
-- Estes são exemplos seguros (longe do meio da rua); ajuste no playtest.
Config.NPCSpawnPoints = {
    vector4(  265.30, -1261.34, 28.86, 178.0), -- Posto Strawberry
    vector4( -724.10, -1330.20, 4.50,  235.0), -- Beirada Vespucci
    vector4(  178.62, -1561.40, 28.27, 219.0), -- Lote vazio Davis
    vector4( 1208.60,  -473.10, 65.50, 254.0), -- Mirror Park
    vector4(-1097.30, -1690.60, 3.95,  149.0), -- Pier Vespucci
    vector4(  730.40,  -966.70, 22.20,  90.0), -- Calçada La Mesa
    vector4( -345.50, -1426.30, 30.30,  88.0), -- Beirada Strawberry
    vector4(  431.80, -1819.20, 27.80, 145.0), -- Davis ave
}

-- Destinos de entrega (oficinas e pátios)
Config.DeliveryPoints = {
    { label = 'Oficina LSC Strawberry', coords = vector4( -337.20, -136.00, 39.00,  250.0) },
    { label = 'Pátio Mecânica Norte',   coords = vector4(  724.40,  -1088.0, 22.20,  175.0) },
    { label = 'Sandy Shores Mecânica',  coords = vector4( 1175.20,  2640.20, 37.80,   0.0) },
    { label = 'Pátio Apreensão Davis',  coords = vector4(  408.40,  -1623.0, 29.30, 230.0) },
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Matching de chamadas de player
-- ─────────────────────────────────────────────────────────────────────────────
Config.PlayerCall = {
    candidateLimit = 3,    -- Quantos guincheiros são notificados por rodada
    acceptTimeout  = 30,   -- Segundos para aceitar antes de passar pro próximo
    maxRetries     = 3,    -- Rodadas antes de NPC oficial assumir
    refusePenalty  = 3,    -- Recusas seguidas para mandar pro fim da fila
    searchRadius   = 5000, -- Raio máximo (m) de busca de guincheiro
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Veículo guincho
-- ─────────────────────────────────────────────────────────────────────────────
Config.TowTruckModel = 'flatbed'
-- Distância máxima (m) que o caminhão pode estar do veículo alvo para anexar
-- (5m = ~1 carro de raio; ajuste se quiser margem maior em playtest, mas
-- valores muito altos abrem brecha pra anexar carro do outro lado da rua)
Config.AttachDistance = 5.0
-- Distância (m) do destino para considerar entrega concluída
Config.DeliveryDistance = 8.0

-- ─────────────────────────────────────────────────────────────────────────────
-- Avaliação
-- ─────────────────────────────────────────────────────────────────────────────
Config.RatingPromptTime = 60 -- Segundos que o cliente tem para avaliar

-- ─────────────────────────────────────────────────────────────────────────────
-- Caixa da Cidade (integração futura — Decreto 009)
-- A diferença entre o que o cliente paga (1×) e o que o guincheiro recebe (10×)
-- sai do "Caixa da Cidade". Por enquanto apenas logamos.
-- ─────────────────────────────────────────────────────────────────────────────
Config.CityTreasuryAccount = 'cfbr_caixa_cidade'

-- ─────────────────────────────────────────────────────────────────────────────
-- Debug
-- ─────────────────────────────────────────────────────────────────────────────
Config.Debug = false
