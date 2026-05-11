-- ╔════════════════════════════════════════════════════════════════════════════╗
-- ║  CFBR Guincho — Schema do banco de dados                                   ║
-- ║  Decreto Nº 014                                                            ║
-- ║  Execute uma única vez no MySQL do servidor.                               ║
-- ╚════════════════════════════════════════════════════════════════════════════╝

-- Registro de guincheiros ativos
CREATE TABLE IF NOT EXISTS `cfbr_guincho_drivers` (
    `citizenid`      VARCHAR(50) PRIMARY KEY,
    `status`         ENUM('offline','online','busy') DEFAULT 'offline',
    `grade`          INT DEFAULT 0,
    `rating_avg`     FLOAT DEFAULT 5.0,
    `rating_count`   INT DEFAULT 0,
    `total_rides`    INT DEFAULT 0,
    `total_earnings` INT DEFAULT 0,
    `last_active`    TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX `idx_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Histórico de corridas
CREATE TABLE IF NOT EXISTS `cfbr_guincho_rides` (
    `id`                 INT AUTO_INCREMENT PRIMARY KEY,
    `driver_citizenid`   VARCHAR(50) NULL,
    `client_citizenid`   VARCHAR(50) NULL,            -- NULL se for missão NPC
    `vehicle_plate`      VARCHAR(10),
    `vehicle_class`      VARCHAR(20),
    `tow_type`           VARCHAR(10),                 -- light / medium / heavy
    `origin_x`           FLOAT, `origin_y` FLOAT, `origin_z` FLOAT,
    `destination_x`      FLOAT, `destination_y` FLOAT, `destination_z` FLOAT,
    `distance_km`        FLOAT,
    `payment`            INT,
    `is_player_call`     TINYINT(1) DEFAULT 0,
    `multiplier_applied` INT DEFAULT 1,               -- 1 ou 10
    `rating`             INT NULL,                    -- 1-5 quando avaliado
    `status`             ENUM('pending','in_progress','completed','cancelled') DEFAULT 'pending',
    `created_at`         TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `completed_at`       TIMESTAMP NULL,
    INDEX `idx_driver`   (`driver_citizenid`),
    INDEX `idx_client`   (`client_citizenid`),
    INDEX `idx_status`   (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Pool de NPCs spawnados
CREATE TABLE IF NOT EXISTS `cfbr_guincho_npc_pool` (
    `id`            INT AUTO_INCREMENT PRIMARY KEY,
    `entity_netid`  INT,                              -- network id do entity
    `model`         VARCHAR(50),
    `x`             FLOAT, `y` FLOAT, `z` FLOAT, `h` FLOAT,
    `spawned_at`    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `claimed_by`    VARCHAR(50) NULL,
    `status`        ENUM('available','claimed','completed') DEFAULT 'available',
    INDEX `idx_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
