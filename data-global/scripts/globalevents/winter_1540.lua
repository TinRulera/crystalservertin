local winter = GlobalEvent("Winter1540Map")

function winter.onStartup()
	if configManager.getString(configKeys.MAP_NAME) ~= "world" then
		return true
	end

	-- This overlay uses absolute coordinates. Keep the main world's spawn and house files.
	Game.loadMap(DATA_DIRECTORY .. "/world/15.40/winter.otbm")
	return true
end

winter:register()
