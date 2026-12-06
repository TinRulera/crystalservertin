function onUpdateDatabase()
	local statements = {
		[[CREATE TABLE IF NOT EXISTS `bot_active_players` (`player_id` INT UNSIGNED NOT NULL PRIMARY KEY) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
		[[CREATE TABLE IF NOT EXISTS `bot_commands` (`id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY, `bot_name` VARCHAR(255) NOT NULL, `command` TEXT NOT NULL, `processed` TINYINT(1) NOT NULL DEFAULT 0, `result` MEDIUMTEXT NULL, `executed_at` BIGINT UNSIGNED NULL, INDEX `idx_pending` (`processed`,`id`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
	}
	for _, statement in ipairs(statements) do
		if not db.query(statement) then
			error("Could not create bot command table")
		end
	end
end
