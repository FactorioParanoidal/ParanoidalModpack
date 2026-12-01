require "gui"
local paranoidal_debug = require("paranoidal-debug-chat")

local function onGuiClick(event)
	local element = event.element
	if not (element and element.valid and element.name == "close") then return end
	local player = game.get_player(event.player_index)
	local legend = player and player.valid and player.gui.left.EMC_frame
	if legend and legend.valid and element.parent == legend and legend.close == element
		and legend.get_mod() == script.mod_name and element.get_mod() == script.mod_name then
		legend.destroy()
	end
end
	
local function onResearchFinished()
	for _, p in pairs(game.players) do
		local guiLeft = p.gui.left
		if guiLeft.EMC_frame then
			guiLeft.EMC_frame.destroy()
			legendDropdown(guiLeft)
		end
	end
end

local function pprint(msg)
	paranoidal_debug.print(tostring(msg))
end

local function rechart(msg)
	pprint(msg)
	for _,force in pairs(game.forces) do
		force.rechart()
	end
end
	
local function destroyOldMainGuiButton()
	for _,p in pairs(game.players) do
		if p.gui.top.EMC_legend_Main then
			p.gui.top.EMC_legend_Main.destroy()
		end
		if p.gui.left.EMC_legend_Main then
			p.gui.left.EMC_legend_Main.destroy()
		end
	end	
end

local function modChange(event)
	local change = event.mod_changes and event.mod_changes[script.mod_name]
	if not change then return end

	local previousOldEMCModVersion, currentNewEMCModVersion = change.old_version, change.new_version
	if not (previousOldEMCModVersion or currentNewEMCModVersion) then return end
	destroyOldMainGuiButton()
	if previousOldEMCModVersion == nil then 
		rechart("Enhanced Map Colors установлен впервые: обновление цветов карты")
		return
	end -- no previous mod
	if currentNewEMCModVersion == nil then
		rechart("Enhanced Map Colors удалён: обновление цветов карты")
		return
	end --mod removed ¯\_(ツ)_/¯
	if helpers.compare_versions(previousOldEMCModVersion, currentNewEMCModVersion) < 0 then
		rechart("Enhanced Map Colors обновлён: обновление цветов карты")
		return
	end	-- mod was updated, rechart map
end

local function customInputForLegend(event)
	local guiLeft = game.players[event.player_index].gui.left
	if guiLeft["EMC_frame"] == nil then
		legendDropdown(guiLeft)
	else
		guiLeft["EMC_frame"].destroy()
	end
end

script.on_event(defines.events.on_gui_click, onGuiClick)

script.on_event(defines.events.on_research_finished, onResearchFinished)

--redraws map to update colors when mod is installed on old save games.
script.on_configuration_changed(modChange)

--fix later?
--script.on_event("EMC-Hotkey", customInputForLegend) --open/close gui legend
