-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md.

local version = require("__reskins-library__.api.version")
local control = require("__reskins-library__.prototypes.functions.control-functions")
local debug_chat = require("paranoidal-debug-chat")

local supported_mods = {
	angels = {
		"angelsrefining", "angelssmelting", "angelspetrochem", "angelsbioprocessing",
		"angelsaddons-storage", "angelsindustries",
	},
	bobs = {
		"bobassembly", "bobelectronics", "bobequipment", "bobgreenhouse", "boblogistics",
		"bobmining", "bobmodules", "bobores", "bobplates", "bobpower", "bobrevamp",
		"bobtech", "bobvehicleequipment", "bobwarfare",
	},
	compatibility = {
		"aai-loaders", "miniloader", "loaders-modernized", "miniloader-redux", "LoaderRedux",
		"deadlock-beltboxes-loaders", "vanilla-loaders-hd", "DeadlockCrating", "mini-machines",
		"CircuitProcessing", "angels-smelting-extended", "paranoidal-clowns", "extendedangels",
		"RealisticReactorGlow", "P-U-M-P-S", "NauvisDay", "classic-beacon", "classic-mining-drill",
		"semi-classic-mining-drill", "IntermodalContainers",
	},
}

local function recipient(player)
	return player and player.admin and player.mod_settings["reskins-lib-display-notifications"].value
end

local function highlight(value)
	return { "", "[color=#9cdcfe]", value, "[/color]" }
end

local function notify(player, message)
	debug_chat.print({ "", "[", { "reskins-library.reskins-suite-name" }, "] ", message }, player)
end

local function check_for_missing_reskin(player)
	local active = script.active_mods
	if not (active["reskins-bobs"] or active["reskins-angels"] or active["reskins-compatibility"]) then return end
	for suite, supported in pairs(supported_mods) do
		if not active["reskins-" .. suite] and not storage.notify[suite] then
			local first, count = nil, 0
			for _, name in ipairs(supported) do
				if active[name] then
					first = first or name
					count = count + 1
				end
			end
			if first then
				local source = highlight({ "?", { "reskins-supported-mods." .. first }, { "mod-name." .. first }, first })
				local target = highlight({ "reskins-library.reskins-" .. suite .. "-mod-name" })
				if count == 1 then
					notify(player, { "reskins-notifications.reskins-notify-missing-single", source, target })
				else
					notify(player, { "reskins-notifications.reskins-notify-missing-multiple", source, count - 1, target })
				end
				storage.notify[suite] = true
			end
		end
	end
end

local function crossed(change, release)
	return change and version.is_older(change.old_version, release) and version.is_same_or_newer(change.new_version, release)
end

script.on_init(control.on_init)
script.on_configuration_changed(function(event)
	control.update_notifications(event.mod_changes)
	local change = event.mod_changes["reskins-library"]
	local blend = crossed(change, "1.0.4")
	local compatibility = crossed(change, "1.1.3") and not script.active_mods["reskins-compatibility"]
		and (script.active_mods["reskins-bobs"] or script.active_mods["reskins-angels"])
	for _, player in pairs(game.connected_players) do
		if recipient(player) then
			check_for_missing_reskin(player)
			if blend then
				notify(player, { "reskins-updates.reskins-lib-1-0-4-update", { "mod-setting-name.reskins-lib-blend-mode" } })
			end
			if compatibility then
				notify(player, { "reskins-updates.reskins-lib-1-1-3-update", highlight({ "reskins-library.reskins-compatibility-mod-name" }) })
			end
		end
	end
end)

script.on_event(defines.events.on_player_joined_game, function(event)
	local player = game.get_player(event.player_index)
	if recipient(player) then
		-- An unchanged local version can load a save with the old status records.
		control.update_notifications({})
		check_for_missing_reskin(player)
	end
end)
