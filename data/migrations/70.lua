function onUpdateDatabase()
	logger.info("Updating database to version 70 (15.40 bounty tasks)")
	assert(
		db.query([[
		ALTER TABLE `player_bounty_tasks`
		ADD COLUMN `elite_points` int unsigned NOT NULL DEFAULT 0,
		ADD COLUMN `elite_mode` int unsigned NOT NULL DEFAULT 0,
		ADD COLUMN `elite_promotion` int unsigned NOT NULL DEFAULT 0,
		ADD COLUMN `weekly_talisman` int unsigned NOT NULL DEFAULT 0,
		ADD COLUMN `double_reroll` int unsigned NOT NULL DEFAULT 0,
		MODIFY `active_reward_points` smallint unsigned NOT NULL DEFAULT 0,
		MODIFY `talisman_damage_level` smallint unsigned NOT NULL DEFAULT 0,
		MODIFY `talisman_lifeleech_level` smallint unsigned NOT NULL DEFAULT 0,
		MODIFY `talisman_loot_level` smallint unsigned NOT NULL DEFAULT 0,
		MODIFY `talisman_bestiary_level` smallint unsigned NOT NULL DEFAULT 0
	]]),
		"Failed to migrate player_bounty_tasks to version 70"
	)
end
