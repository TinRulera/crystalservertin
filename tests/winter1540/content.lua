-- Run from repository root with Lua 5.1+ or texlua. No live database required.
CORE_DIRECTORY = "data"
local function read(path)
	local file = assert(io.open(path))
	local data = file:read("*a")
	file:close()
	return data
end
local items = read("data/items/items.xml")
local constants = read("src/lua/functions/core/game/lua_enums.cpp")
for name in read("data/winter1540/monsters.lua"):gmatch("%u[%u_]+") do
	if name:match("^CONST_") or name:match("^COMBAT_") or name:match("^RARITY_") or name:match("^BESTY_") then
		assert(constants:find(name, 1, true) or name:match("^RARITY_"), name)
		_G[name] = name
	end
end

local function test(pack, modern)
	local monsters, npcs, handlers, races = {}, {}, {}, {}
	local total, hunts, bosses, actors, people = 0, 0, 0, 0, 0
	Game = {}
	function Game.isLookTypeRegistered(id)
		return id > 0 and (modern or id < 1988)
	end
	function Game.createMonsterType(name)
		return { register = function(_, m)
			assert(not monsters[name], name)
			monsters[name] = m
			total = total + 1
			assert(Game.isLookTypeRegistered(m.outfit.lookType))
			assert(m.health > 0 and m.health == m.maxHealth)
			local race = m.raceId or (m.bosstiary and m.bosstiary.bossRaceId)
			if race then
				assert(not races[race] and m.experience > 0)
				races[race] = name
			end
			if m.Bestiary then
				hunts = hunts + 1
				assert(m.flags.isPreyable and m.Bestiary.SecondUnlock < m.Bestiary.toKill)
				assert(#m.elements == 7 and #m.attacks >= 2)
			elseif m.bosstiary then
				bosses = bosses + 1
				assert(m.flags.rewardBoss and m.bosstiary.bossRace)
			else
				actors = actors + 1
				assert(m.experience == 0 and #m.loot == 0)
			end
			for _, entry in ipairs(m.loot) do
				assert(items:find('id="' .. entry.id .. '"', 1, true))
			end
			for _, attack in ipairs(m.attacks) do
				assert(attack.maxDamage < 0 and attack.minDamage >= attack.maxDamage)
				if attack.name == "combat" then assert(attack.effect and attack.type) end
			end
		end }
	end
	function Game.createNpcType(name)
		assert(not npcs[name])
		local npc = { addDialogOptions = function() end }
		function npc:register(config)
			assert(config.name == name and Game.isLookTypeRegistered(config.outfit.lookType))
			people = people + 1
			npcs[name] = self
		end
		return npc
	end
	KeywordHandler = { new = function() return {} end }
	FocusModule = KeywordHandler
	NpcHandler = { new = function()
		return {
			setMessage = function() end,
			setCallback = function(self, _, cb) self.cb = cb end,
			addModule = function(self, _, name) handlers[name] = self end,
			checkInteraction = function() return true end,
			say = function(self, text) self.reply = text end,
		}
	end }
	MsgContains = function(msg, keyword) return msg == keyword end
	Player = function(p) return p end
	local player = { getBountyPoints = function() return 71 end, getRerollTasks = function() return 4 end,
		kv = function() return { get = function() return 23 end } end }
	dofile(pack .. "/monster/winter_1540.lua")
	dofile(pack .. "/npc/winter_1540.lua")
	for name, m in pairs(monsters) do
		for _, summon in ipairs(m.summon and m.summon.summons or {}) do
			assert(monsters[summon.name], name)
		end
	end
	for name, npc in pairs(npcs) do
		local handler = assert(handlers[name])
		for _, word in ipairs({ "job", "tasks", "rewards" }) do
			handler.reply = nil
			assert(handler.cb(npc, player, 1, word) and handler.reply)
			if word == "tasks" then assert(handler.reply:find("71 bounty")) end
			if word == "rewards" then assert(handler.reply:find("23 Cosmetic")) end
		end
	end
	assert(total == 31 and hunts == 12 and bosses == 5 and actors == 14 and people == 20)
	assert(monsters["Giant Rat"].outfit.lookType == (modern and 1993 or 305))
	print(pack, modern and "1540" or "fallback", total, people)
end
for _, pack in ipairs({ "data-global", "data-crystal" }) do
	test(pack, false)
	test(pack, true)
end

-- Exercise the timer used by the XP event without loading other event callbacks.
local script = read("data/events/scripts/player.lua")
local timer = assert(script:match("(local function useStaminaXpBoost.-)local function useConcoctionTime"))
local run = assert((loadstring or load)(timer .. "\nreturn useStaminaXpBoost"))()
local minutes, seconds, percent = 2, 60, 50
local p = {
	getId = function() return 1 end,
	getXpBoostTime = function() return seconds end,
	setXpBoostTime = function(_, value) seconds = value end,
	setXpBoostPercent = function(_, value) percent = value end,
	kv = function() return {
		get = function(_, key) assert(key == "reward-minutes") return minutes end,
		set = function(_, key, value) assert(key == "reward-minutes") minutes = value end,
	} end,
}
NextUseXpStamina = { [1] = os.time() - 1 }
run(p)
assert(minutes == 1 and seconds == 0 and percent == 0)
run(p)
assert(minutes == 1)
NextUseXpStamina[1] = os.time() - 1
run(p)
assert(minutes == 0 and seconds == 0)
logger = { info = function() end }
db = { query = function() return false end }
dofile("data/migrations/70.lua")
assert(not pcall(onUpdateDatabase))
db.query = function(sql) return sql:find("ALTER TABLE") ~= nil end
assert(pcall(onUpdateDatabase))
print("OK: independent XP timers and migration error propagation")
