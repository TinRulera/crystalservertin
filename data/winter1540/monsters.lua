local unpack = table.unpack or unpack
-- Crystal 15.40. Local race IDs are provisional until matched with client staticdata.
-- Damage, loot, fallback outfits and encounter tuning are server-side choices.
local families = {
	rat = { "Mammal", BESTY_RACE_MAMMAL, 305, 5964, "Rattica" },
	greed = { "Elemental", BESTY_RACE_ELEMENTAL, 293, 8136, "Ratlantis" },
	omega = { "Construct", BESTY_RACE_CONSTRUCT, 67, 6005, "Onyx Massif" },
}
local elements = { COMBAT_PHYSICALDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_FIREDAMAGE, COMBAT_DEATHDAMAGE, COMBAT_ENERGYDAMAGE, COMBAT_HOLYDAMAGE, COMBAT_ICEDAMAGE }
local effects = { CONST_ME_HITAREA, CONST_ME_POISONAREA, CONST_ME_FIREAREA, CONST_ME_MORTAREA, CONST_ME_ENERGYAREA, CONST_ME_HOLYDAMAGE, CONST_ME_ICEAREA }
local rat = { -10, -10, 0, 25, 0, 25, 25 }
local greed = { -5, 25, 25, -10, -15, 35, -10 }
-- name, family, look, race, health, xp, armor, speed, melee, special element, range, resistances
local hunts = {
	{ "Giant Rat", "rat", 1993, 3001, 3000, 2700, 30, 125, 320, 2, 1, rat },
	{ "Greedcarrier Rat", "rat", 1994, 3002, 3300, 3300, 35, 130, 350, 4, 3, rat },
	{ "Hoarder Rat", "rat", 1995, 3003, 4000, 4400, 35, 115, 430, 1, 1, rat },
	{ "Greed Elemental", "greed", 1998, 3004, 4250, 3750, 42, 155, 360, 6, 4, greed },
	{ "Greedweaver", "greed", 1999, 3005, 4500, 4500, 50, 185, 400, 2, 4, { -5, 25, 25, -10, -10, 35, -15 } },
	{ "Greater Greed", "greed", 2000, 3006, 5500, 6250, 60, 170, 530, 3, 1, greed },
	{ "Omega Bastion", "omega", 1989, 3007, 10600, 8400, 106, 170, 710, 3, 3, { 5, 4, 8, -10, -9, -8, -5 } },
	{ "Omega Battler", "omega", 1990, 3008, 11200, 9000, 110, 195, 850, 1, 1, { 3, 10, 18, -4, -8, -14, -7 } },
	{ "Omega Bulwark", "omega", 1988, 3009, 11400, 8600, 108, 170, 790, 5, 1, { 5, 4, 8, -12, -4, -6, -6 } },
	{ "Omega Cinderflayer", "omega", 1989, 3010, 31400, 45500, 115, 178, 1550, 3, 4, { 6, 4, 8, -10, -9, -8, -5 } },
	{ "Omega Moonbreaker", "omega", 1988, 3011, 33800, 48500, 120, 182, 1700, 5, 1, { 8, 4, 8, -12, -4, -6, -6 } },
	{ "Omega Rampart", "omega", 1990, 3012, 34500, 50500, 107, 202, 1850, 1, 1, { 6, 8, 18, -4, -8, -14, -7 } },
}

local function make(name, family, look, hp, xp, armor, speed, hit, school, distance, resist)
	local skin = Game.isLookTypeRegistered(look) and look or family[3]
	local m = {
		description = name:lower(), health = hp, maxHealth = hp, experience = xp, speed = speed,
		outfit = { lookType = skin }, corpse = family[4], race = family == families.omega and "energy" or "blood",
		changeTarget = { interval = 4000, chance = 12 }, strategiesTarget = { nearest = 80, damage = 20 },
		flags = { hostile = hit > 0, attackable = true, isPreyable = false, canPushItems = true, canPushCreatures = true,
			staticAttackChance = 90, targetDistance = distance, runHealth = 0 },
		defenses = { defense = armor, armor = armor }, attacks = {}, elements = {}, loot = {},
	}
	for i, value in ipairs(resist) do
		m.elements[i] = { type = elements[i], percent = value }
	end
	if hit > 0 then
		m.attacks = {
			{ name = "melee", interval = 2000, chance = 100, minDamage = 0, maxDamage = -hit },
			{ name = "combat", interval = 2000, chance = 24, type = elements[school], range = 7,
				minDamage = -math.floor(hit * 0.4), maxDamage = -hit, radius = distance > 1 and 2 or 3,
				effect = effects[school], target = distance > 1 },
		}
	end
	if xp > 0 then
		m.loot = {
			{ id = 3035, chance = 85000, maxCount = math.min(100, math.ceil(xp / 500)) },
			{ id = 3031, chance = 90000, maxCount = 100 },
			{ id = 3032, chance = 3200, maxCount = 2 },
			{ id = 3043, chance = math.min(12000, math.floor(xp / 4)) },
		}
	end
	return m
end

for _, row in ipairs(hunts) do
	local name, group, look, id, hp, xp, armor, speed, hit, school, distance, resist = unpack(row)
	local family = families[group]
	local m = make(name, family, look, hp, xp, armor, speed, hit, school, distance, resist)
	local hard = hp >= 30000
	m.raceId = id
	m.flags.isPreyable = true
	m.Bestiary = {
		class = family[1], race = family[2], toKill = hard and 5000 or 2500,
		FirstUnlock = hard and 200 or 100, SecondUnlock = hard and 2000 or 1000,
		CharmsPoints = hard and 100 or 50, Stars = hard and 5 or 4, Occurrence = 0, Locations = family[5],
	}
	Game.createMonsterType(name):register(m)
end

-- Map event objects have no experience or loot. A zero hit marks a passive object.
local actors = {
	{ "Ash Jellyfish", 452, 5250, 370, 5 }, { "Ashen Beast", 67, 75000, 1300, 3 },
	{ "Cheese of Death", 19, 1, 0, 1 }, { "Cinder Cocoon", 19, 1000, 0, 1 },
	{ "Cinder Leech", 19, 7500, 540, 3 }, { "Filthy The Pet Slime", 19, 20, 0, 1 },
	{ "Greed Tentacle", 293, 5000, 420, 4 }, { "Hungry Shark", 453, 4500, 450, 1 },
	{ "Omega Shade", 67, 8000, 750, 4 }, { "Onyx Beast", 67, 75000, 1350, 5 },
	{ "Ratinue Guard", 305, 7500, 460, 1 }, { "Rattila", 1996, 50000, 880, 2 },
	{ "Roaming Breeze", 293, 1, 0, 1 }, { "Weapon Rack", 67, 30000, 0, 1 },
}
for _, row in ipairs(actors) do
	local name, look, hp, hit, school = unpack(row)
	local m = make(name, name == "Rattila" and families.rat or families.omega, look, hp, 0, 40, hit > 0 and 155 or 0, hit, school, 1, {})
	m.corpse = 0
	Game.createMonsterType(name):register(m)
end

local bosses = {
	{ "Ratasha", "rat", 1997, 3020, 50000, 17500, 770, 2, "Ratinue Guard", { -15, -15, 0, -15, 0, 0, 15 } },
	{ "Rathena", "rat", 1997, 3021, 50000, 17500, 850, 5, "Ratinue Guard" },
	{ "Rathilda", "rat", 1997, 3022, 50000, 17500, 820, 2, "Filthy The Pet Slime" },
	{ "The Greedking", "greed", 2001, 3023, 75000, 100000, 1100, 6, "Greed Tentacle", { -12, 15, 15, -18, -18, 0, -18 } },
	{ "Banner's Nemesis", "omega", 1992, 3024, 160000, 100000, 1650, 3, "Omega Shade", { 0, 40 } },
}
for _, row in ipairs(bosses) do
	local name, group, look, id, hp, xp, hit, school, summon, resist = unpack(row)
	local m = make(name, families[group], look, hp, xp, 95, 190, hit, school, 1, resist or {})
	m.flags.rewardBoss = true
	m.bosstiary = { bossRaceId = id, bossRace = group == "rat" and RARITY_BANE or RARITY_ARCHFOE }
	m.summon = { maxSummons = 3, summons = { { name = summon, interval = 10000, chance = 35, count = 1 } } }
	m.attacks[3] = { name = "combat", interval = 4000, chance = 25, type = COMBAT_PHYSICALDAMAGE,
		minDamage = -math.floor(hit / 3), maxDamage = -hit, length = 6, spread = 2, effect = CONST_ME_HITAREA, target = false }
	Game.createMonsterType(name):register(m)
end
