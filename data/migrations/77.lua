function onUpdateDatabase()
    -- Preserve imported legacy values for future conversion to Crystal cosmetics.
    if not db.query("CREATE TABLE IF NOT EXISTS bot_legacy_cosmetic_storage (player_id INT UNSIGNED NOT NULL, `key` INT UNSIGNED NOT NULL, `value` INT NOT NULL, PRIMARY KEY (player_id, `key`))") then return false end
    local scope = " FROM player_storage s JOIN players p ON p.id=s.player_id JOIN accounts a ON a.id=p.account_id WHERE a.id=65000 AND a.name='botaccount' AND s.`key` BETWEEN 10001001 AND 10003000"
    if not db.query("INSERT IGNORE INTO bot_legacy_cosmetic_storage (player_id,`key`,`value`) SELECT s.player_id,s.`key`,s.`value`" .. scope) then return false end
    if not db.query("DELETE s" .. scope) then return false end
    logger.info("[BotSeed] Archived incompatible Canary cosmetic storage keys")
    return true
end
