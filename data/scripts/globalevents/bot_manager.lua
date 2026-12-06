-- ============================================================================
-- Bot Manager -- Load bots on startup
-- Bots load at their last saved position (players.posx/y/z from normal server save).
-- Inactive bots are truly offline — removed from the world when deactivated.
-- Use /cavebot <name> active|inactive to control bots.
-- ============================================================================

-- Staging position — kept as fallback for brand-new bots with no prior loginPosition.
-- INACTIVE_STAGING_POS is no longer used as the "home" for inactive bots.
-- local INACTIVE_STAGING_POS = Position(31970, 32283, 7)

-- Startup: load all bot players from database
local botStartup = GlobalEvent("BotStartup")

function botStartup.onStartup()
	if not Game.botEngineLoaded() then
		return true
	end
	if BOT_CONFIG.MASTER_DISABLE then
		logger.warn("[BotManager] MASTER_DISABLE=true — bot startup skipped (lag-investigation Test 1)")
		return true
	end
	local worldId = Game.getBotWorldId()
	logger.info("[BotManager] Starting bot system for world " .. worldId)

	-- Clear stale cast_broadcasters from previous run/crash
	-- CAST cleanup must be scoped by character ownership; never clear other worlds.
	-- Leave stale broadcaster cleanup to the CAST lifecycle.

	-- BOT_LIVENESS_PACK Phase C.1: visual-identity reroll. Every server restart
	-- shuffles each bot's looktype + addons + colors + mount + mount colors.
	-- Bots ALREADY own the full catalog (mounts + outfits via player_storage seeded
	-- by tools/bot_population_generator/generate.py) — these UPDATEs just pick a
	-- different row from the owned set. Runs BEFORE Game.loadBotPlayer below so
	-- the in-memory Player object reads the fresh values on load. ~3 sync queries,
	-- ~150ms total blocking time (negligible vs the rest of startup).
	-- Only triggers at GLOBALEVENT_STARTUP — /cavebot reload does NOT hit this
	-- path (it goes through createBotEngine + bot re-registration without touching
	-- this onStartup), which matches the user's "reroll every daily restart" intent.
	if configManager.getBoolean(configKeys.BOT_PERSONALITY_REROLL_ON_RESTART) then
		logger.info("[BotManager] Rerolling visual identity (looktype + addons + colors + mount) for all bots...")
		-- 1. Pick a random OWNED outfit (lookType<<16|addons) per bot from player_storage.
		--    MySQL 8.0 window function — runs in <100ms for ~123k storage rows.
		db.query([[
			UPDATE players p
			INNER JOIN (
				SELECT player_id, value,
				       ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY RAND()) AS rn
				  FROM player_storage
				 WHERE `key` BETWEEN 10001001 AND 10001500
			) s ON p.id = s.player_id AND s.rn = 1
			   SET p.looktype = FLOOR(s.value / 65536),
			       p.lookaddons = FLOOR(RAND() * 4)
			 WHERE p.account_id = ]] .. BOT_CONFIG.BOT_ACCOUNT_ID .. " AND p.world_id = " .. worldId)
		-- 2. Randomize the four outfit-color bytes + four mount-color bytes (palette 0..132).
		db.query([[
			UPDATE players SET
			  lookbody      = FLOOR(RAND() * 133),
			  lookfeet      = FLOOR(RAND() * 133),
			  lookhead      = FLOOR(RAND() * 133),
			  looklegs      = FLOOR(RAND() * 133),
			  lookmountbody = FLOOR(RAND() * 133),
			  lookmountfeet = FLOOR(RAND() * 133),
			  lookmounthead = FLOOR(RAND() * 133),
			  lookmountlegs = FLOOR(RAND() * 133)
			WHERE account_id = ]] .. BOT_CONFIG.BOT_ACCOUNT_ID .. " AND world_id = " .. worldId)
		-- 3. Pick a random mount id 1..235 as the current mount. mountChancePct (in
		--    bot_engine.cpp activateBot) decides whether the bot is actually mounted.
		db.query([[
			UPDATE player_storage ps
			INNER JOIN players p ON p.id = ps.player_id
			   SET ps.value = FLOOR(1 + RAND() * 235)
			 WHERE p.account_id = ]] .. BOT_CONFIG.BOT_ACCOUNT_ID .. " AND p.world_id = " .. worldId .. [[
			   AND ps.`key` = 10002011]])
		logger.info("[BotManager] Visual identity reroll complete.")
	end

	-- Resolve new bot spawn positions against the loaded map, not upstream coordinates.
	local towns = Game.getTowns()
	local validTowns = {}
	for _, town in pairs(towns) do
		local pos = town:getTemplePosition()
		local tile = Tile(pos)
		if tile and tile:getGround() then
			validTowns[#validTowns + 1] = town
		end
	end
	table.sort(validTowns, function(a, b) return a:getId() < b:getId() end)
	if #validTowns == 0 then
		logger.warn("[BotManager] No valid town temple found; bot startup skipped")
		return true
	end
	local pending = db.storeQuery("SELECT id FROM players WHERE account_id = " .. BOT_CONFIG.BOT_ACCOUNT_ID .. " AND world_id=" .. worldId .. " AND deletion=0 AND posx=0 AND posy=0 AND posz=0 ORDER BY id")
	if pending then
		local index = 0
		repeat
			local town = validTowns[index % #validTowns + 1]
			local pos = town:getTemplePosition()
			if not db.query(string.format("UPDATE players SET town_id=%d,posx=%d,posy=%d,posz=%d WHERE id=%d AND account_id=%d AND world_id=%d", town:getId(), pos.x, pos.y, pos.z, Result.getNumber(pending, "id"), BOT_CONFIG.BOT_ACCOUNT_ID, worldId)) then
				Result.free(pending)
				logger.warn("[BotManager] Could not assign bot temple; startup skipped")
				return true
			end
			index = index + 1
		until not Result.next(pending)
		Result.free(pending)
		logger.info("[BotManager] Assigned valid temple positions to " .. index .. " new bots")
	end
	-- Retain the legacy staging tile for other engine paths.
	Game.createTile(Position(31970, 32283, 7), true)

	-- Query all bot characters ordered by id ASC (= level ASC, since bots are seeded sorted by level).
	-- We fetch all then stratify in Lua so any TARGET_ONLINE < total still covers the full
	-- level/vocation range (otherwise LIMIT N would clip to the lowest-level slice).
	local query = "SELECT `id`, `name` FROM `players` WHERE `account_id` = " .. BOT_CONFIG.BOT_ACCOUNT_ID .. " AND `world_id` = " .. worldId .. " AND `deletion` = 0 ORDER BY `id` ASC"

	local resultId = db.storeQuery(query)

	if not resultId then
		logger.warn("[BotManager] No bot players found in database (account_id=" .. BOT_CONFIG.BOT_ACCOUNT_ID .. ")")
		return true
	end

	local allBotNames = {}
	repeat
		table.insert(allBotNames, Result.getString(resultId, "name"))
	until not Result.next(resultId)
	Result.free(resultId)

	-- Stratified selection: evenly-spaced indices across [1, total] so we get diverse levels
	-- + vocations regardless of TARGET_ONLINE. Deterministic across restarts so
	-- bot_state_persistence rows stay coherent.
	local total = #allBotNames
	local target = BOT_CONFIG.TARGET_ONLINE
	local botNames = {}

	-- 2026-05-28 test override: when target == 1 AND BOT_CONFIG.SINGLE_BOT_NAME is set,
	-- load that specific bot (useful for isolated cast-watch perf testing on a chosen
	-- high-level character rather than the lowest-id bot stratification picker would return).
	if target == 1 and BOT_CONFIG.SINGLE_BOT_NAME and BOT_CONFIG.SINGLE_BOT_NAME ~= "" then
		local found = false
		for _, n in ipairs(allBotNames) do
			if n == BOT_CONFIG.SINGLE_BOT_NAME then
				table.insert(botNames, n)
				found = true
				break
			end
		end
		if not found then
			logger.warn("[BotManager] SINGLE_BOT_NAME '" .. BOT_CONFIG.SINGLE_BOT_NAME .. "' not in DB; falling back to stratified pick")
		end
	end

	if #botNames == 0 then
		if target >= total then
			botNames = allBotNames
		else
			for i = 0, target - 1 do
				local idx = math.floor(i * total / target) + 1
				table.insert(botNames, allBotNames[idx])
			end
		end

		-- 2026-05-28 extension: when target > 1 AND SINGLE_BOT_NAME is set, ensure the
		-- named bot is in the picked set. If missing, replace the last entry with it.
		-- Keeps the stratified diversity while guaranteeing the cast-watched bot is loaded.
		if target > 1 and BOT_CONFIG.SINGLE_BOT_NAME and BOT_CONFIG.SINGLE_BOT_NAME ~= "" then
			local already = false
			for _, n in ipairs(botNames) do
				if n == BOT_CONFIG.SINGLE_BOT_NAME then
					already = true
					break
				end
			end
			if not already then
				-- Verify the named bot exists in DB
				local existsInDB = false
				for _, n in ipairs(allBotNames) do
					if n == BOT_CONFIG.SINGLE_BOT_NAME then
						existsInDB = true
						break
					end
				end
				if existsInDB then
					botNames[#botNames] = BOT_CONFIG.SINGLE_BOT_NAME
					logger.info("[BotManager] Forced inclusion of '" .. BOT_CONFIG.SINGLE_BOT_NAME .. "' replacing last stratified pick")
				else
					logger.warn("[BotManager] SINGLE_BOT_NAME '" .. BOT_CONFIG.SINGLE_BOT_NAME .. "' not in DB; using stratified pick as-is")
				end
			end
		end
	end

	logger.info("[BotManager] Found " .. total .. " bots in database, loading " .. #botNames .. " (stratified across level/vocation) as INACTIVE...")

	-- Load bots with staggered timing to avoid startup spike (100ms per bot)
	for i, name in ipairs(botNames) do
		addEvent(function()
			logger.info("[BotStartupTrace] before load: " .. name)
			local player = Game.loadBotPlayer(name)
			logger.info("[BotStartupTrace] after load: " .. name)
			if player then
				local guid = player:getGuid()
				logger.info("[BotStartupTrace] GUID resolved: " .. tostring(guid))
				BotPlayers[guid] = player
				logger.info("[BotStartupTrace] cached: " .. name)

				-- Register death handler
				player:registerEvent("BotDeath")
				logger.info("[BotStartupTrace] death event registered: " .. name)

				-- Log every 10th bot
				if i % 10 == 0 or i == #botNames then
					logger.info("[BotManager] Loaded bot " .. i .. "/" .. #botNames .. ": " .. name)
				end
			else
				logger.warn("[BotManager] Failed to load bot: " .. name)
			end

			-- After all bots loaded, set required quest/access storages
			if i == #botNames then
				-- PERF_INVESTIGATION_2026-05-28: sync bot rows into players_online
				-- exactly once after loading completes. Previously Game::updatePlayersOnline
				-- enumerated every active bot guid into a sync INSERT/DELETE pair on the
				-- dispatcher every 10 minutes; at bots=500 that was ~500ms of dispatcher
				-- blockage. The C++ sweep no longer touches bot rows (account_id=65000
				-- filter in DELETE); we replace the whole bot row set here via async
				-- queries so the dispatcher is never blocked, and re-sync on /cavebot
				-- reload too (this same loading path runs on reload).
				if configManager.getBoolean(configKeys.BOT_PLAYERS_SHOW_AS_ONLINE) then
					local botGuids = {}
					for guid, _ in pairs(BotPlayers) do
						table.insert(botGuids, tostring(guid))
					end
					if #botGuids > 0 then
						local guidList = table.concat(botGuids, ",")
						db.botAsyncQuery(string.format("DELETE FROM `players_online` WHERE `world_id` = %d AND `player_id` IN (SELECT `id` FROM `players` WHERE `account_id` = %d AND `world_id` = %d) AND `player_id` NOT IN (%s)", worldId, BOT_CONFIG.BOT_ACCOUNT_ID, worldId, guidList))
						local valueRows = {}
						for _, g in ipairs(botGuids) do
							table.insert(valueRows, "(" .. g .. "," .. worldId .. ")")
						end
						db.botAsyncQuery("INSERT INTO `players_online` (`player_id`, `world_id`) VALUES " .. table.concat(valueRows, ",") .. " ON DUPLICATE KEY UPDATE world_id=VALUES(world_id)")
						logger.info("[BotManager] Synced " .. #botGuids .. " bot rows to players_online (async)")
					end
				end

				addEvent(function()
					-- Set quest storages so bots can use wagons, shrines, levers, teleports
					local botStorages = {}
					local missingStorages = 0
					local function addStorage(resolve, value)
						local ok, key = pcall(resolve)
						if ok and type(key) == "number" then
							botStorages[key] = value
						else
							missingStorages = missingStorages + 1
						end
					end
						-- The New Frontier (Farmine access — full quest complete)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Questline end, 29) -- final state per freequests
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission01 end, 3)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission02[1] end, 4)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission02.Beaver1 end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission02.Beaver2 end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission02.Beaver3 end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission03 end, 3)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission04 end, 2)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission05[1] end, 2)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission05.KingTibianus end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission05.Leeland end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission05.Angus end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission05.Wyrdin end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission05.Telas end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission05.Humgolf end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission06 end, 5)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission07[1] end, 2)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission08 end, 2)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission09[1] end, 3)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission10[1] end, 2)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.Mission10.MagicCarpetDoor end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.TomeofKnowledge end, 12) -- all 10 tome rewards from Cael (Snake Teleport, Corruption Hole, Zao Palace, etc.)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.ZaoPalaceDoors end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.SnakeHeadTeleport end, 1)
						addStorage(function() return Storage.Quest.U8_54.TheNewFrontier.CorruptionHole end, 1)
						-- Children of the Revolution (Dragonblaze Peaks / Muggy Plains teleport access — quest shown complete)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.Questline end, 21)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.Mission00 end, 2)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.Mission01 end, 3)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.Mission02 end, 5)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.Mission03 end, 3)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.Mission04 end, 6)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.Mission05 end, 3)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.SpyBuilding01 end, 1)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.SpyBuilding02 end, 1)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.SpyBuilding03 end, 1)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.StrangeSymbols end, 1)
						addStorage(function() return Storage.Quest.U8_54.ChildrenOfTheRevolution.teleportAccess end, 1)
						-- Wrath of the Emperor (Zao teleport network — mystic flames at (33136,31248/9,6) need TeleportAccess.Rebel + BossRoom)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Questline end, 29)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission01 end, 3)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission02 end, 3)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission03 end, 3)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission04 end, 3)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission05 end, 3)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission06 end, 5)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission07 end, 6)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission08 end, 2)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission09 end, 2)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission10 end, 6)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission11 end, 2)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Mission12 end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.Rebel end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.Zlak end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.Zizzle end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.SleepingDragon end, 2)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.InnerSanctum end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.AwarnessEmperor end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.Wote10 end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.TeleportAccess.BossRoom end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Bosses.Fury end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Bosses.Wrath end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Bosses.Scorn end, 1)
						addStorage(function() return Storage.Quest.U8_6.WrathOfTheEmperor.Bosses.Spite end, 1)
						-- Threatened Dreams (Feyrist shrine access)
						addStorage(function() return Storage.Quest.U11_40.ThreatenedDreams.Mission01[1] end, 16)
						-- In Service of Yalahar (all 6 city gates: Alchemist/Trade/Arena/Cemetery/Sunken/Factory — quest shown complete)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.TheWayToYalahar end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Questline end, 51) -- >= 45 unlocks all gate mechanisms
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission01 end, 6)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission02 end, 8)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission03 end, 6)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission04 end, 6)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission05 end, 8)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission06 end, 5)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission07 end, 5)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission08 end, 4)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission09 end, 2)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.Mission10 end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SewerPipe01 end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SewerPipe02 end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SewerPipe03 end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SewerPipe04 end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DiseasedDan end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DiseasedBill end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DiseasedFred end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.AlchemistFormula end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.BadSide end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.GoodSide end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.MrWestDoor end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.MrWestStatus end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.TamerinStatus end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.MorikSummon end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.QuaraState end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.QuaraSplasher end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.QuaraSharptooth end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.QuaraInky end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.MatrixState end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.NotesPalimuth end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.NotesAzerus end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DoorToAzerus end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DoorToBog end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DoorToLastFight end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DoorToMatrix end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.DoorToQuara end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.TownsCounter end, 5)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.AbDendriel end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.Darashia end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.Venore end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.Ankrahmun end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.PortHope end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.Thais end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.LibertyBay end, 1)
						addStorage(function() return Storage.Quest.U8_4.InServiceOfYalahar.SearoutesAroundYalahar.Carlin end, 1)
						-- Forgotten Knowledge (Thais fire portal hub + all element teleports — quest shown complete)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.Tomes end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessDeath end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessViolet end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessEarth end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessFire end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessIce end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessGolden end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessLast end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessPortals end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessMachine end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.AccessLavaTeleport end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.LadyTenebrisKilled end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.LloydKilled end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.ThornKnightKilled end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.DragonkingKilled end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.HorrorKilled end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.TimeGuardianKilled end, 1)
						addStorage(function() return Storage.Quest.U11_02.ForgottenKnowledge.LastLoreKilled end, 1)
						-- The Secret Library (full questline complete — Asura Palace mirror, Lotus/Eye Key chests, library teleport)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Questlog end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.LibraryPermission end, 7) -- 7 = quest done, unlocks library teleport at (32177,31925,7)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.Questline end, 7) -- max value (mission complete)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.FlammingOrchid end, 1) -- required for Asura Palace mirror (aid 4910)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.SkeletonNotes end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.StrandHair end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.LotusKey end, 1) -- chest collected flag (key item: 28476)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.EyeKey end, 1) -- chest collected flag (key item: 28477)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.ScribbledNotes end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.EbonyPiece end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.PeacockBallad end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.BlackSkull end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.SilverChimes end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Asuras.Fragrance end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.FalconBastion.Questline end, 3)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.FalconBastion.FalconBastionAccess end, 1)
						-- KillingBosses gates the Falcon Bastion doors (>=4), boats (>=3) and boss
						-- entrance (>=5) via actions_doors.lua/movements_bossEntrance.lua. 5 = all open.
						-- Required by the "Falcons" hunt route (use: waypoints land on these doors).
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.FalconBastion.KillingBosses end, 5)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.Darashia.Questline end, 9)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.LiquidDeath.Questline end, 8)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.MoTA.Questline end, 8)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.MoTA.LeverPermission end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.MoTA.FinalBasin end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.MoTA.SkullSample end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.MoTA.YellowGem end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.MoTA.GreenGem end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.MoTA.RedGem end, 1)
						addStorage(function() return Storage.Quest.U11_80.TheSecretLibrary.SmallIslands.Questline end, 4)
						-- Kilmaresh (Issavi sphynx caves / Cobra Bastion region access — mirrors freequests).
						addStorage(function() return Storage.Quest.U12_20.KilmareshQuest.AccessDoor end, 1)
						addStorage(function() return Storage.Quest.U12_20.KilmareshQuest.Second.Investigating end, 1)
						addStorage(function() return Storage.Quest.U12_20.KilmareshQuest.Sixth.GryphonMask end, 1)
						addStorage(function() return Storage.Quest.U12_20.KilmareshQuest.Sixth.MirrorMask end, 1)
						addStorage(function() return Storage.Quest.U12_20.KilmareshQuest.Sixth.IvoryMask end, 1)
						addStorage(function() return Storage.Quest.U12_20.KilmareshQuest.Sixth.SilverMask end, 1)
						-- Ferumbras Ascension (seal-room hunt access — mirrors freequests + main entrance Access).
						addStorage(function() return Storage.Quest.U10_90.FerumbrasAscension.Access end, 1)
						addStorage(function() return Storage.Quest.U10_90.FerumbrasAscension.FirstDoor end, 1)
						addStorage(function() return Storage.Quest.U10_90.FerumbrasAscension.MonsterDoor end, 1)
						addStorage(function() return Storage.Quest.U10_90.FerumbrasAscension.TarbazDoor end, 1)
						addStorage(function() return Storage.Quest.U10_90.FerumbrasAscension.HabitatsAccess end, 1)
						addStorage(function() return Storage.Quest.U10_90.FerumbrasAscension.TheLordOfTheLiceAccess end, 1)
						addStorage(function() return Storage.Quest.U10_90.FerumbrasAscension.Statue end, 1)
						-- The Lost Brother (single-storage quest)
						addStorage(function() return Storage.Quest.U10_80.TheLostBrotherQuest end, 3)
						-- Lion's Rock (Darashia inner sanctum — entrance teleport at (33128,32308,8)
						-- gates on Questline >= 4; 11 is the final post-reward value)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.Questline end, 11)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.OuterSanctum.Skeleton end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.OuterSanctum.LionsStrength end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.OuterSanctum.LionsBeauty end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.OuterSanctum.LionsTears end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.InnerSanctum.SnakeSign end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.InnerSanctum.LizardSign end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.InnerSanctum.ScorpionSign end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.InnerSanctum.HyenaSign end, 1)
						addStorage(function() return Storage.Quest.U10_70.LionsRock.InnerSanctum.Message end, 1)
						-- Wagon Ticket (Kazordoon ore wagons — year 2099)
						addStorage(function() return Storage.WagonTicket end, 2147483647) -- max INT32 (~year 2038)
					logger.info("[BotManager] Skipped " .. missingStorages .. " unavailable quest storage definitions")
					local storageCount = 0
					for guid, player in pairs(BotPlayers) do
						for key, value in pairs(botStorages) do
							player:setStorageValue(key, value)
						end
						storageCount = storageCount + 1
					end
					logger.info("[BotManager] Set " .. storageCount .. " bot quest/access storages (wagons, shrines, quests)")
					logger.info("[BotManager] All " .. #botNames .. " bots loaded as INACTIVE.")
					logger.info("[BotManager] Use '/cavebot <name> active' to activate a bot at your position.")

					-- Check for persisted state restore (500ms after last bot is registered)
					addEvent(function()
						local cfgResult = db.storeQuery("SELECT `config_value` FROM `bot_startup_config` WHERE `config_key` = 'should_restore_states'")
						if cfgResult then
							local val = Result.getString(cfgResult, "config_value")
							Result.free(cfgResult)
							if val == "1" then
								logger.info("[BotManager] Restore flag set — restoring persisted bot states...")
								Game.botRestoreStates()
								-- restoreAllStates() already deletes bot_state_persistence rows internally.
								-- Clear the flag so a crash before next graceful shutdown doesn't re-restore stale data.
								db.botAsyncQuery("UPDATE `bot_startup_config` SET `config_value`='0' WHERE `config_key`='should_restore_states'")
								logger.info("[BotManager] Bot state restore complete. Restore flag cleared.")
							else
								logger.info("[BotManager] No restore flag — bots activating fresh.")
							end
						else
							logger.warn("[BotManager] bot_startup_config not found — bots activate fresh.")
						end
					end, 500)
				end, 2000)
			end
			logger.info("[BotStartupTrace] callback completed: " .. name)
		end, i * 100)
	end

	return true
end

botStartup:register()

-- Population manager: DISABLED — only polls bot_commands table for admin control
-- Max bytes of a command result persisted to bot_commands.result.
-- The column is TEXT (65535 BYTES), and db.escapeString can at worst double the length, so
-- 32000 is the largest provably safe cap. The previous value was 4096, which silently truncated
-- longer replies with no error -- the perf harness reads structured output back through this
-- channel, and a half-JSON reply parses as garbage rather than failing loudly.
local BOT_CMD_RESULT_MAX = 32000

local botManager = GlobalEvent("BotManager")

function botManager.onThink(interval)
	if not Game.botEngineLoaded() then
		return true
	end
	-- Global command queue poll (so MySQL-based commands still work).
	-- JITTER FIX 2026-06-10: async — the sync db.storeQuery blocked the dispatcher
	-- for the full round-trip incl. databaseLock convoy behind worker-thread DB
	-- bursts (measured 376ms and 643ms tonight via DB_SYNC_SLOW). Command
	-- processing becomes eventually-consistent within the same 10s window.
	db.botAsyncStoreQuery("SELECT `id`, `bot_name`, `command` FROM `bot_commands` WHERE `processed` = 0 ORDER BY `id` ASC LIMIT 10", function(cmdResult)
		if cmdResult then
			repeat
				local cmdId = Result.getNumber(cmdResult, "id")
				local botName = Result.getString(cmdResult, "bot_name")
				local cmd = Result.getString(cmdResult, "command")

				local resultText
				-- Global reload: parse `reload [debug,N | debug off]`
				-- _global / reload              → plain hot-reload, preserve current active set
				-- _global / reload debug,1      → hot-reload + activate 1 bot with debug stream
				-- _global / reload debug off    → hot-reload + activate all bots, clear debug
				local low = cmd:lower()
				if botName == "_global" and (low == "reload" or low:match("^reload%s")) then
					local opts = { source = "queue" }
					-- Parse from `cmd` (original case), NOT `low` — bot names must survive.
					local dbgSpec, dbgNames = BotSystem.parseDebugSpec(cmd)
					if dbgSpec then
						opts.debugCount = dbgSpec
						opts.debugBotNames = dbgNames
					end
					local rv = BotSystem.executeReload(opts)
					resultText = (rv and rv.message) or "reload returned nil"
				else
					resultText = Game.botCommand(botName, cmd) or ""
					logger.info("[BotManager] Command '" .. cmd .. "' for '" .. botName .. "': " .. resultText)
				end

				-- Persist result + timestamp (mark processed in same statement)
				db.botAsyncQuery(string.format("UPDATE `bot_commands` SET `processed` = 1, `result` = %s, `executed_at` = %d WHERE `id` = %d", db.escapeString(resultText:sub(1, BOT_CMD_RESULT_MAX)), os.time(), cmdId))
			until not Result.next(cmdResult)
			Result.free(cmdResult)
		end
	end)

	return true
end

botManager:interval(BOT_CONFIG.MANAGER_INTERVAL)
botManager:register()

-- Shutdown handler: save all active bot states to DB before server stops.
-- Sets should_restore_states=1 so next boot restores where bots left off.
local botShutdown = GlobalEvent("BotShutdown")

function botShutdown.onShutdown()
	if not Game.botEngineLoaded() then
		return true
	end
	logger.info("[BotManager] Server shutting down — saving bot states...")
	Game.botSaveStates()
	db.query("INSERT INTO `bot_startup_config` (`config_key`, `config_value`) " .. "VALUES ('should_restore_states', '1') " .. "ON DUPLICATE KEY UPDATE `config_value` = '1'")
	logger.info("[BotManager] Bot states saved. Restore flag set for next boot.")
	return true
end

botShutdown:register()
