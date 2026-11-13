-- ZYRA STORE | zyra_adminmenu
CREATE TABLE IF NOT EXISTS `zyra_bans` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `ban_id` VARCHAR(16) NOT NULL,
    `name` VARCHAR(64) NOT NULL,
    `license` VARCHAR(64) NULL,
    `discord` VARCHAR(64) NULL,
    `ip` VARCHAR(48) NULL,
    `reason` VARCHAR(255) NOT NULL,
    `banned_by` VARCHAR(64) NOT NULL,
    `expire` INT NOT NULL DEFAULT 0,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`), KEY `idx_license` (`license`), KEY `idx_discord` (`discord`), KEY `idx_ip` (`ip`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `zyra_admin_logs` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `admin` VARCHAR(64) NOT NULL,
    `action` VARCHAR(16) NOT NULL,
    `target` VARCHAR(64) NULL,
    `detail` VARCHAR(160) NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
