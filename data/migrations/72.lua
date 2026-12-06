function onUpdateDatabase()
	logger.info("Creating bot runtime persistence tables")
	local statements = {
		[[CREATE TABLE IF NOT EXISTS `bot_startup_config` (`config_key` VARCHAR(128) NOT NULL PRIMARY KEY, `config_value` TEXT NOT NULL) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
		[[CREATE TABLE IF NOT EXISTS `bot_state_persistence` (`guid` INT UNSIGNED NOT NULL PRIMARY KEY, `name` VARCHAR(255) NOT NULL, `ai_state` TINYINT UNSIGNED NOT NULL DEFAULT 0, `hunt_script_id` INT UNSIGNED NULL, `hunt_phase` INT UNSIGNED NULL, `waypoint_idx` INT UNSIGNED NULL, `kill_count` INT UNSIGNED NULL, `travel_dest_town_id` INT UNSIGNED NULL) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
	}
	for _, statement in ipairs(statements) do
		if not db.query(statement) then
			error("Could not create bot runtime persistence table")
		end
	end
end
