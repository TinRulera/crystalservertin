-- Exercise the automatic loader without a running game world.
local event, mapName, loaded
DATA_DIRECTORY = "data-global"
configKeys = { MAP_NAME = 1 }
configManager = { getString = function(key)
	assert(key == configKeys.MAP_NAME)
	return mapName
end }
function GlobalEvent(name)
	assert(name == "Winter1540Map")
	return { register = function(self) event = self end }
end
Game = { loadMap = function(path)
	assert(not loaded)
	loaded = path
end }
dofile("data-global/scripts/globalevents/winter_1540.lua")
mapName = "another-world"
assert(event.onStartup() and not loaded)
mapName = "world"
assert(event.onStartup() and loaded == "data-global/world/15.40/winter.otbm")
local file = assert(io.open(loaded, "rb"))
assert(file:read(10) == "\0\0\0\0\254\0\4\0\0\0")
file:close()
print("OK: 15.40 overlay only loads with the global world")
