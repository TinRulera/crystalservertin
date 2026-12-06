function onUpdateDatabase()
	local statements = {
		[[CREATE TABLE IF NOT EXISTS `bot_chat_emissions` (
			`id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
			`ts` INT UNSIGNED NOT NULL,
			`bot_guid` INT UNSIGNED NOT NULL,
			`category` VARCHAR(32) NOT NULL,
			`phrase_idx` SMALLINT UNSIGNED NOT NULL,
			`channel_id` SMALLINT UNSIGNED NOT NULL DEFAULT 0,
			`text_hash` BIGINT UNSIGNED NOT NULL DEFAULT 0,
			KEY `ts_idx` (`ts`), KEY `bot_idx` (`bot_guid`), KEY `category_idx` (`category`)
		) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
		[[CREATE TABLE IF NOT EXISTS `bot_hub_presence_60s` (
			`id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
			`ts` INT UNSIGNED NOT NULL,
			`hub_name` VARCHAR(64) NOT NULL,
			`hub_x` SMALLINT UNSIGNED NOT NULL,
			`hub_y` SMALLINT UNSIGNED NOT NULL,
			`hub_z` TINYINT UNSIGNED NOT NULL,
			`bot_count_within_2` SMALLINT UNSIGNED NOT NULL,
			KEY `ts_idx` (`ts`), KEY `hub_idx` (`hub_name`)
		) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
		[[CREATE TABLE IF NOT EXISTS `bot_house_origin` (
		`house_id` INT NOT NULL,
		`bot_guid` INT NOT NULL,
		`created_at` INT NOT NULL DEFAULT 0,
		PRIMARY KEY (`house_id`)
	) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3]],
		[[CREATE TABLE IF NOT EXISTS `bot_house_origin_items` (
		`id` INT NOT NULL AUTO_INCREMENT,
		`house_id` INT NOT NULL,
		`pos_x` INT NOT NULL,
		`pos_y` INT NOT NULL,
		`pos_z` INT NOT NULL,
		`item_id` INT NOT NULL,
		`count` INT NOT NULL DEFAULT 1,
		`seq` INT NOT NULL DEFAULT 0,
		PRIMARY KEY (`id`),
		KEY `house_id_index` (`house_id`)
	) ENGINE=InnoDB DEFAULT CHARSET=utf8mb3]],
		[[CREATE TABLE IF NOT EXISTS `bot_test_commands` (`id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY, `command` VARCHAR(255) NOT NULL, `executed` TINYINT(1) NOT NULL DEFAULT 0, `executed_at` BIGINT UNSIGNED NULL, KEY `idx_pending` (`executed`,`id`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
	}
	for _, statement in ipairs(statements) do
		if not db.query(statement) then
			error("Could not create bot auxiliary table")
		end
	end
end
