--[[
    server/database.lua — Wrappers oxmysql com prepared statements.
    Tudo que toca o banco passa por aqui. Comentado em PT-BR.
]]

DB = {}

-- ─────────────────────────────────────────────────────────────────────────────
-- Drivers
-- ─────────────────────────────────────────────────────────────────────────────

--[[ Garante que existe um registro pro citizenid; cria com status offline. ]]
function DB.UpsertDriver(citizenid, grade)
    return MySQL.prepare.await([[
        INSERT INTO cfbr_guincho_drivers (citizenid, grade)
        VALUES (?, ?)
        ON DUPLICATE KEY UPDATE grade = VALUES(grade)
    ]], { citizenid, grade or 0 })
end

function DB.SetDriverStatus(citizenid, status)
    return MySQL.prepare.await(
        'UPDATE cfbr_guincho_drivers SET status = ? WHERE citizenid = ?',
        { status, citizenid }
    )
end

function DB.GetDriver(citizenid)
    return MySQL.single.await(
        'SELECT * FROM cfbr_guincho_drivers WHERE citizenid = ?',
        { citizenid }
    )
end

function DB.GetOnlineDrivers()
    return MySQL.query.await(
        "SELECT * FROM cfbr_guincho_drivers WHERE status IN ('online','busy')"
    ) or {}
end

--[[ Atualiza estatísticas após uma corrida concluída. ]]
function DB.AddDriverEarnings(citizenid, amount)
    return MySQL.prepare.await([[
        UPDATE cfbr_guincho_drivers
           SET total_rides    = total_rides + 1,
               total_earnings = total_earnings + ?
         WHERE citizenid = ?
    ]], { amount, citizenid })
end

--[[ Aplica avaliação à média móvel ponderada (Welford simplificado). ]]
function DB.ApplyRating(citizenid, rating)
    local d = DB.GetDriver(citizenid)
    if not d then return end
    local count = (d.rating_count or 0) + 1
    local newAvg = ((d.rating_avg or 5.0) * (d.rating_count or 0) + rating) / count
    return MySQL.prepare.await([[
        UPDATE cfbr_guincho_drivers
           SET rating_avg = ?, rating_count = ?
         WHERE citizenid = ?
    ]], { newAvg, count, citizenid })
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Rides
-- ─────────────────────────────────────────────────────────────────────────────

function DB.CreateRide(data)
    return MySQL.prepare.await([[
        INSERT INTO cfbr_guincho_rides
            (driver_citizenid, client_citizenid, vehicle_plate, vehicle_class, tow_type,
             origin_x, origin_y, origin_z,
             destination_x, destination_y, destination_z,
             distance_km, payment, is_player_call, multiplier_applied, status)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        data.driver_citizenid, data.client_citizenid,
        data.vehicle_plate, data.vehicle_class, data.tow_type,
        data.origin.x, data.origin.y, data.origin.z,
        data.destination.x, data.destination.y, data.destination.z,
        data.distance_km, data.payment,
        data.is_player_call and 1 or 0,
        data.multiplier_applied or 1,
        data.status or 'pending',
    })
end

function DB.UpdateRideStatus(rideId, status, completed)
    if completed then
        return MySQL.prepare.await(
            'UPDATE cfbr_guincho_rides SET status = ?, completed_at = NOW() WHERE id = ?',
            { status, rideId }
        )
    end
    return MySQL.prepare.await(
        'UPDATE cfbr_guincho_rides SET status = ? WHERE id = ?',
        { status, rideId }
    )
end

function DB.SetRideDriver(rideId, citizenid)
    return MySQL.prepare.await(
        'UPDATE cfbr_guincho_rides SET driver_citizenid = ? WHERE id = ?',
        { citizenid, rideId }
    )
end

function DB.SetRideRating(rideId, rating)
    return MySQL.prepare.await(
        'UPDATE cfbr_guincho_rides SET rating = ? WHERE id = ?',
        { rating, rideId }
    )
end

function DB.GetRide(rideId)
    return MySQL.single.await(
        'SELECT id, driver_citizenid, client_citizenid, rating, status FROM cfbr_guincho_rides WHERE id = ?',
        { rideId }
    )
end

function DB.GetDriverHistory(citizenid, limit)
    return MySQL.query.await([[
        SELECT id, vehicle_plate, distance_km, payment, is_player_call,
               rating, status, created_at, completed_at
          FROM cfbr_guincho_rides
         WHERE driver_citizenid = ?
         ORDER BY id DESC
         LIMIT ?
    ]], { citizenid, limit or 20 }) or {}
end

function DB.GetTodayDriverStats(citizenid)
    return MySQL.single.await([[
        SELECT
            COALESCE(SUM(payment), 0)                                 AS total_earnings,
            SUM(CASE WHEN is_player_call = 1 THEN 1 ELSE 0 END)       AS player_rides,
            SUM(CASE WHEN is_player_call = 0 THEN 1 ELSE 0 END)       AS npc_rides
          FROM cfbr_guincho_rides
         WHERE driver_citizenid = ?
           AND status = 'completed'
           AND DATE(completed_at) = CURDATE()
    ]], { citizenid })
end

-- ─────────────────────────────────────────────────────────────────────────────
-- NPC pool
-- ─────────────────────────────────────────────────────────────────────────────

function DB.AddNPC(netid, model, coords)
    return MySQL.prepare.await([[
        INSERT INTO cfbr_guincho_npc_pool (entity_netid, model, x, y, z, h)
        VALUES (?, ?, ?, ?, ?, ?)
    ]], { netid, model, coords.x, coords.y, coords.z, coords.w or 0.0 })
end

function DB.RemoveNPC(id)
    return MySQL.prepare.await('DELETE FROM cfbr_guincho_npc_pool WHERE id = ?', { id })
end

function DB.SetNPCStatus(id, status, claimedBy)
    return MySQL.prepare.await(
        'UPDATE cfbr_guincho_npc_pool SET status = ?, claimed_by = ? WHERE id = ?',
        { status, claimedBy, id }
    )
end

function DB.CountNPCsAvailable()
    local r = MySQL.single.await(
        "SELECT COUNT(*) AS n FROM cfbr_guincho_npc_pool WHERE status = 'available'"
    )
    return (r and r.n) or 0
end

--[[ Limpa registros antigos (chamado no resource start). ]]
function DB.PurgeStaleNPCs()
    return MySQL.query.await('DELETE FROM cfbr_guincho_npc_pool')
end
