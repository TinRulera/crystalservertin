function onUpdateDatabase()
	if
		not db.query(
			[[CREATE TABLE IF NOT EXISTS `bot_nav_events` (`id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY, `event_type` VARCHAR(64) NOT NULL, `hunt_script_id` INT UNSIGNED NOT NULL DEFAULT 0, `route_town_id` INT NOT NULL DEFAULT 0, `route_type` VARCHAR(64) NOT NULL DEFAULT '', `hunt_script_name` VARCHAR(128) NOT NULL DEFAULT '', `town_name` VARCHAR(64) NOT NULL DEFAULT '', `event_count` BIGINT UNSIGNED NOT NULL DEFAULT 0, `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, UNIQUE KEY `idx_event` (`event_type`,`hunt_script_id`,`route_town_id`,`route_type`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]]
		)
	then
		error("Could not create bot navigation diagnostics")
	end
end
