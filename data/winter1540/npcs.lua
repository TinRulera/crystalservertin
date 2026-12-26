-- Coordinate-independent dialogue. Travel, levers and quest progression need the map.
local people = {
	{ "Angler", 128, "I fish the coast. Even the sharks have started avoiding the warm currents." },
	{ "Ash Sentry", 131, "I watch the gorge. Watch for the Omega Battlers before you move past the sentries." },
	{ "Avarice", 293, "I collect debts in the Greed Dimension. A crown is a very expensive debt." },
	{ "Bureaucrat", 132, "I keep the ledgers. Every missing coin has a name beside it." },
	{ "Elwood", 129, "I study the fishing grounds. Look for ripples before you cast." },
	{ "Gandralph", 130, "I keep records from the warrens. Paratcelsus may recognise your documents." },
	{ "Griffin", 134, "I scout the slopes. A narrow passage is a poor place to meet an Omega Rampart." },
	{ "Honeycube", 19, "I follow the scent of honey. The rats seem to prefer cheese." },
	{ "Incognito Captain Banner", 136, "Keep your voice down. I need a route through Onyx Massif that avoids the patrols." },
	{ "Lemuel", 128, "I check the supplies. Keep a spare rope and shovel if you explore the warrens." },
	{ "Lieutenant Gaultier", 131, "I organise patrols. Give the Cinderflayers no room to surround you." },
	{ "Mate Pique", 129, "I keep the watch aboard ship. The captain has unfinished business in the gorge." },
	{ "Paratcelsus", 305, "I study the rats of Rattica. Bring order to the documents before you tackle the sewer valves." },
	{ "Ratcket", 56, "I know the outskirts. Follow the tracks of the Hoarder Rats into Rattica." },
	{ "Rogue Captain Banner", 139, "I hunt my nemesis. Beware of the shades on the way to the battlefield." },
	{ "Rumourmonger", 133, "I trade in stories. Ask the king of Ratlantis what happened to his court." },
	{ "Socrates", 305, "I remember Ratlantis before the flood. Seek the aristocrats before you face the Greedking." },
	{ "The Jester", 134, "I make people laugh. Even a king can lose his crown to a rat." },
	{ "Truffles", 56, "I sniff out hidden food. That cheese is not as harmless as it looks." },
	{ "Walton", 128, "I mend fishing lines. Ask Angler what has been swimming near the coast." },
}

local function register(name, look, job)
	local kind = Game.createNpcType(name)
	local handler = NpcHandler:new(KeywordHandler:new())
	kind.onThink = function(npc, interval) handler:onThink(npc, interval) end
	kind.onAppear = function(npc, creature) handler:onAppear(npc, creature) end
	kind.onDisappear = function(npc, creature) handler:onDisappear(npc, creature) end
	kind.onMove = function(npc, creature, from, to) handler:onMove(npc, creature, from, to) end
	kind.onSay = function(npc, creature, channel, message) handler:onSay(npc, creature, channel, message) end
	kind.onCloseChannel = function(npc, creature) handler:onCloseChannel(npc, creature) end
	handler:setMessage(MESSAGE_GREET, "Hello, |PLAYERNAME|. Ask about my {job}, your {tasks} or {rewards}.")
	handler:setCallback(CALLBACK_MESSAGE_DEFAULT, function(npc, creature, channel, message)
		local player = Player(creature)
		if not player or not handler:checkInteraction(npc, creature) then return false end
		local reply
		if MsgContains(message, "job") or MsgContains(message, "mission") then
			reply = job
		elseif MsgContains(message, "tasks") then
			reply = string.format("You have %d bounty points and %d reroll tokens. Choose Elite before rolling for a tougher hunt.", player:getBountyPoints(), player:getRerollTasks())
		elseif MsgContains(message, "rewards") then
			reply = string.format("You have %d Cosmetic Tokens. Visit a reward shrine to claim today's reward for free.", player:kv():get("cosmetic-tokens") or 0)
		else
			return false
		end
		handler:say(reply, npc, creature)
		return true
	end)
	handler:addModule(FocusModule:new(), name, true, true, false)
	kind:addDialogOptions("job", "tasks", "rewards", "bye")
	kind:register({
		name = name, description = name, health = 100, maxHealth = 100, walkInterval = 2000, walkRadius = 1,
		outfit = { lookType = Game.isLookTypeRegistered(look) and look or 128, lookHead = 57, lookBody = 79, lookLegs = 95, lookFeet = 115 },
		flags = { floorchange = false },
	})
end

for _, row in ipairs(people) do
	register(row[1], row[2], row[3])
end
