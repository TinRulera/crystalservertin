function onUpdateDatabase()
    logger.info("Updating database to version 70 (Expert PvP frag weights)")
    if not db.query("ALTER TABLE `player_kills` ADD COLUMN IF NOT EXISTS `weight` smallint(5) UNSIGNED NOT NULL DEFAULT 100") then
        error("Could not add player_kills.weight")
    end
end
