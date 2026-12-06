-- Import the bundled seed data before the bot engine starts.
function onUpdateDatabase()
    local function run(sql)
        if not db.query(sql) then error("Bot seed SQL failed") end
    end
    local function import(path)
        local file = assert(io.open(path, "r"), "Missing bot seed: " .. path)
        local statement = ""
        for line in file:lines() do
            if not line:match("^%s*%-%-") and not line:match("^%s*/%*!") and not line:match("^%s*LOCK TABLES") and not line:match("^%s*UNLOCK TABLES") then
                statement = statement .. line .. "\n"
                if line:match(";%s*$") then
                    if not statement:match("^%s*$") then run(statement) end
                    statement = ""
                end
            end
        end
        file:close()
        assert(statement:match("^%s*$"), "Incomplete bot seed SQL: " .. path)
    end
    import("database/bots/00_bot_schema.sql")
    -- Session variables and transactions are intentionally not used across db.query calls.
    local file = assert(io.open("database/bots/02_crystal_population.sql", "r"))
    for line in file:lines() do
        if line:match("^INSERT INTO") then
            line = line:gsub("@bot_world", "(SELECT MIN(id) FROM worlds)"):gsub("@bot_town", "1")
            run(line)
        end
    end
    file:close()
    local account = db.storeQuery("SELECT id FROM accounts WHERE id=65000 AND name='botaccount' AND type=1")
    assert(account, "Bot account 65000 is missing or occupied")
    Result.free(account)
    import("database/bots/11_bot_market_item_prices.sql")
    for part = 1, 10 do
        local seed = assert(io.open("data/bot/seed/storage_" .. part .. ".tsv", "r"))
        for line in seed:lines() do
            local name, values = line:match("^([^\t]+)\t(.+)$")
            if name then
                local id = db.storeQuery("SELECT id FROM players WHERE account_id=65000 AND name=" .. db.escapeString(name))
                if id then
                    local guid = Result.getNumber(id, "id")
                    Result.free(id)
                    local tuples = {}
                    for key, value in values:gmatch("(%d+),(-?%d+)") do
                        tuples[#tuples + 1] = "(" .. guid .. "," .. key .. "," .. value .. ")"
                    end
                    if #tuples > 0 then
                        run("INSERT INTO player_storage (player_id,`key`,`value`) VALUES " .. table.concat(tuples, ",") .. " ON DUPLICATE KEY UPDATE value=player_storage.value")
                    end
                end
            end
        end
        seed:close()
    end
    logger.info("[BotSeed] Population, market reference and cosmetic storages imported")
end
