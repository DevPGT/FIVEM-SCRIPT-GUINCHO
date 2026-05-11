--[[
    server/payments.lua — Camada de pagamento.
    TODO o pagamento PASSA por aqui — nunca faça AddMoney direto em outro lugar.
    Implementa a regra do multiplier 10× anti-NPC (Decreto Nº 008).

    Regra de ouro:
      • Cliente paga         = pricePerKm × distanceKm  (1×)
      • Guincheiro recebe    = pricePerKm × distanceKm × Config.PlayerMultiplier (10×)
      • Diferença (9×)       = sai do Caixa da Cidade (Decreto 009 — futuro)
]]

local QBX = exports.qbx_core

Payments = {}

--[[ Helper interno — busca Player ou nil. ]]
local function getPlayer(src)
    if not src or src == 0 then return nil end
    return QBX:GetPlayer(src)
end

--[[ Helper interno — busca Player offline pelo citizenid (para pagar guincheiro
     que deslogou no meio da corrida — fallback: armazena pendente). ]]
local function getPlayerByCitizenId(citizenid)
    return QBX:GetPlayerByCitizenId(citizenid)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Pagamento de missão NPC
-- Guincheiro recebe valor base (1×). Sem cobrança de cliente.
-- ─────────────────────────────────────────────────────────────────────────────
function Payments.PayNPCMission(driverSrc, driverCid, amount, reason)
    local p = getPlayer(driverSrc)
    if p then
        p.Functions.AddMoney('bank', amount, reason or 'guincho-npc')
    else
        -- Fallback: tenta pelo citizenid (caso o source mudou). Idealmente offline pay.
        local op = getPlayerByCitizenId(driverCid)
        if op then op.Functions.AddMoney('bank', amount, reason or 'guincho-npc') end
    end
    DB.AddDriverEarnings(driverCid, amount)
    if Config.Debug then
        print(('[CFBR Guincho] NPC pay → %s recebeu R$ %d (%s)'):format(driverCid, amount, reason or 'npc'))
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Pagamento de chamada de player
-- - Cliente paga 1× (base)
-- - Guincheiro recebe 10×
-- - Diferença sai do Caixa da Cidade
-- Retorna true/false (false = cliente sem grana).
-- ─────────────────────────────────────────────────────────────────────────────
function Payments.PayPlayerRide(clientSrc, clientCid, driverSrc, driverCid, distanceKm, towType)
    local clientCharge = Shared.CalculatePayment(towType, distanceKm, false) -- 1×
    local driverPay    = Shared.CalculatePayment(towType, distanceKm, true)  -- 10×
    local treasuryDiff = driverPay - clientCharge

    -- Debita do cliente
    local cp = getPlayer(clientSrc)
    if not cp then return false, 0, 0 end

    -- Tenta debitar do banco; se não tiver, tenta do dinheiro.
    local ok = cp.Functions.RemoveMoney('bank', clientCharge, 'guincho-corrida')
    if not ok then
        ok = cp.Functions.RemoveMoney('cash', clientCharge, 'guincho-corrida')
    end
    if not ok then
        return false, clientCharge, driverPay
    end

    -- Paga guincheiro
    local dp = getPlayer(driverSrc)
    if dp then
        dp.Functions.AddMoney('bank', driverPay, 'guincho-corrida-player')
    else
        local odp = getPlayerByCitizenId(driverCid)
        if odp then odp.Functions.AddMoney('bank', driverPay, 'guincho-corrida-player') end
    end
    DB.AddDriverEarnings(driverCid, driverPay)

    -- Loga a diferença que sai do Caixa da Cidade (integração futura — Decreto 009)
    if Config.Debug then
        print(('[CFBR Guincho] Player ride → cliente %s pagou R$ %d, guincheiro %s recebeu R$ %d, Caixa cobre R$ %d')
            :format(clientCid, clientCharge, driverCid, driverPay, treasuryDiff))
    end
    -- Hook para integração futura com Decreto 009 (Caixa da Cidade)
    TriggerEvent('cfbr_caixa:server:registerExpense', Config.CityTreasuryAccount, treasuryDiff,
        ('guincho:subsidio:%s'):format(driverCid))

    return true, clientCharge, driverPay
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Cobrança de cancelamento (cliente cancela depois do guincheiro aceitar)
-- ─────────────────────────────────────────────────────────────────────────────
function Payments.ChargeCancelFee(clientSrc)
    local cp = getPlayer(clientSrc)
    if not cp then return false end
    local ok = cp.Functions.RemoveMoney('bank', Config.CancelFee, 'guincho-cancelamento')
    if not ok then
        cp.Functions.RemoveMoney('cash', Config.CancelFee, 'guincho-cancelamento')
    end
    return true
end
