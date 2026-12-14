-- Sets up the global table and parses settings

local setup = {}
local util = scripts.util
local metatables = scripts.metatables
local defaultTrash = require("default-trash")
local config = require("config")
local protocache = require("scripts.protocache")

local helpers = scripts.helpers
local _ = helpers.on

function setup.on_init()
	storage.cache = storage.cache or {}
	storage.distrEvents = storage.distrEvents or {}
	storage.settings = storage.settings or {}
	storage.defaultTrash = setup.generateTrashItemList()
	storage.remoteIgnoredEntities = storage.remoteIgnoredEntities or {}

	-- Paranoidal: allowed entities and fuel/ammo upgrade lists are lazy per-session caches
	-- (scripts/protocache.lua) instead of full prototype scans stored in every save.
	storage.allowedEntities = nil
	storage.fuelList = nil
	storage.ammoList = nil

	-- GUI events are saved in storage.guiEvents["EVENT NAME"][PLAYER INDEX][GUI ELEMENT INDEX]
	storage.guiEvents = storage.guiEvents or
	{
		onCheckedStateChanged   = {},
		onClicked               = {},
		onElementChanged        = {},
		onSelectionStateChanged = {},
		onTextChanged           = {},
		onValueChanged          = {},
		onConfirmed             = {},
		onSelectedTabChanged    = {},
		onSwitchStateChanged    = {},
		onLocationChanged       = {},
	}

	for _,force in pairs(game.forces) do
		setup.enableLogisticsTab(force)
	end

	for player_index,player in pairs(game.players) do
		setup.setupPlayer(player_index, player)
	end
end

setup.on_configuration_changed = setup.on_init

function setup.on_player_created(event)
	setup.setupPlayer(event.player_index)
end

function setup.setupPlayer(player_index, player)
	player = _(player or game.players[player_index])
	setup.createPlayerCache(player_index)
	setup.migrateSettings(player)			
end

function setup.createPlayerCache(index)
	storage.cache[index] = storage.cache[index] or {}
	storage.cache[index].items = storage.cache[index].items or {}
	storage.cache[index].markers = storage.cache[index].markers or {}
	metatables.use(storage.cache[index].markers, "entityAsIndex")
	storage.cache[index].entities = storage.cache[index].entities or {}
	metatables.use(storage.cache[index].entities, "entityAsIndex")
end

local function migrateTrash(player, prefs)
	local rules = prefs and prefs.customTrash
	if not rules then return end
	local point = player:requesterPoint()
	if not (point and point.valid) then return end

	local section, slot
	for item, count in pairs(rules) do
		if storage.defaultTrash[item] == count then
			rules[item] = nil
		elseif prototypes.item[item] and type(count) == "number" and count >= 0 and count <= 4294967295 and count % 1 == 0 then
			if not section then
				section = point.add_section() -- private to this requester, not a force-wide named group
				if not section then return end
				slot = 1
			end
			section.set_slot(slot, {value = {type = "item", name = item}, min = 0, max = count})
			local stored = section.get_slot(slot)
			if stored and stored.value and (stored.value.type or "item") == "item" and stored.value.name == item
				and (stored.min or 0) == 0 and stored.max == count then
				rules[item] = nil
				slot = slot + 1
			end
		end
	end
	if section and slot == 1 then point.remove_section(section.index) end
	if next(rules) == nil then prefs.customTrash = nil end
end

function setup.on_player_joined_game(event)
	local player = game.get_player(event.player_index)
	if player then migrateTrash(_(player), storage.settings[event.player_index]) end
end

function setup.migrateSettings(player)
	local settings = storage.settings[player.index] or {}
	storage.settings[player.index] = settings

	-- default values
	if settings.distributionMode == nil             then settings.distributionMode = "distribute" end
	if settings.fuelLimit == nil             		then settings.fuelLimit = 0.5 end
	if settings.fuelLimitType == nil         		then settings.fuelLimitType = "stacks" end
	if settings.ammoLimit == nil             		then settings.ammoLimit = 0.5 end
	if settings.ammoLimitType == nil         		then settings.ammoLimitType = "stacks" end

	if settings.enableDragDistribute == nil         then settings.enableDragDistribute = true end
	if settings.dragUseFuelLimit == nil             then settings.dragUseFuelLimit = true end
	if settings.dragUseAmmoLimit == nil             then settings.dragUseAmmoLimit = true end
	if settings.takeFromInventory == nil            then settings.takeFromInventory = true end
	if settings.takeFromCar == nil                  then settings.takeFromCar = true end
	if settings.replaceItems == nil                 then settings.replaceItems = true end
	if settings.distributionDelay == nil            then settings.distributionDelay = 0.9 end

	if settings.enableInventoryCleanupHotkey == nil then settings.enableInventoryCleanupHotkey = true end
	if settings.cleanupRequestOverflow == nil       then settings.cleanupRequestOverflow = true end
	if settings.dropTrashToChests == nil then
		-- Only these two versions pass through the old key's retirement below.
		local legacy = settings.version == "1.0.0" or settings.version == "1.0.2"
		settings.dropTrashToChests = not (legacy and settings.dropTrashTFueloChests == false)
	end
	if settings.dropTrashToOutput == nil       		then settings.dropTrashToOutput = true end
	if settings.cleanupUseFuelLimit == nil       	then settings.cleanupUseFuelLimit = true end
	if settings.cleanupUseAmmoLimit == nil       	then settings.cleanupUseAmmoLimit = true end
	if settings.cleanupDropRange == nil       		then settings.cleanupDropRange = 30 end

	if settings.ignoredEntities == nil       		then settings.ignoredEntities = {} end

	-- migrate settings from old mod versions
	if settings.version == nil then
		settings.version                = "1.0.0"
		settings.enableDragDistribute   = player.mod_settings["enable-ed"].value
		settings.takeFromCar            = player.mod_settings["take-from-car"].value
		settings.cleanupRequestOverflow = player.mod_settings["cleanup-logistic-request-overflow"].value
		settings.dropTrashToChests      = player.mod_settings["drop-trash-to-chests"].value
		settings.distributionDelay      = player.mod_settings["distribution-delay"].value
		settings.cleanupDropRange       = player.mod_settings["max-inventory-cleanup-drop-range"].value

		if player:is("valid") then
			migrateTrash(player, settings)
			if not settings.customTrash and player:setting("enableInventoryCleanupHotkey") and _(player:logisticSlots()):is("empty") then
				setup.addDefaultLogisticSlots(player)
			end
		end
		dlog("Player ("..player.name..") settings migrated from none to 1.0.0")
	else
		-- A previous attempt can be refused, e.g. before personal logistics research.
		if player:is("valid") then migrateTrash(player, settings) end
	end

	-- Add default logistic slot configuration
	if settings.version == "1.0.0" then
		settings.version = "1.0.2"

		dlog("Player ("..player.name..") settings migrated from 1.0.0 to 1.0.2")
	end

	if settings.version == "1.0.2" then
		settings.version = "1.0.3"

		settings.dropTrashTFueloChests = nil

		dlog("Player ("..player.name..") settings migrated from 1.0.2 to 1.0.3")
	end

	if settings.version == "1.0.3" then
		settings.version = "1.0.8"

		storage.lastCharts = nil
		storage.lastCharacters = nil

		dlog("Player ("..player.name..") settings migrated from 1.0.3 to 1.0.8")
	end

	--if settings.version == "0.3.x" then
		-- ...
	-- end
end

function setup.addDefaultLogisticSlots(player)
	local logisticPoint = _(player:requesterPoint())
	
	if logisticPoint:is("valid") then
		local slotCount = 1
		local section = logisticPoint.add_section("Even Distribution (default settings)")
		-- section.active = false
		logisticPoint.enabled = false

		_(config.defaultLogisticSlots)
			:wherepair(
				function(item) -- {1=item,2=count}
					local prototype = prototypes.item[item[1]]
					return prototype and storage.defaultTrash[item[1]] ~= item[2] * prototype.stack_size
				end,
				function(item,count)
					section.set_slot(slotCount, {
						value = item,
						min = 0,
						max = count * prototypes.item[item].stack_size,
					})
					slotCount = slotCount + 1
				end)
	end
end

function setup.on_force_created(event)
	setup.enableLogisticsTab(event.force or event.destination)
end

setup.on_forces_merged = setup.on_force_created
setup.on_technology_effects_reset = setup.on_force_created

function setup.on_runtime_mod_setting_changed(event)
	if event.setting == "disable-inventory-cleanup" then

		for _,force in pairs(game.forces) do
			setup.enableLogisticsTab(force) 
		end

		-- -- add default logistic slots when enabling shift+c (if all slots are empty)
		-- if settings.global["disable-inventory-cleanup"].value == false then
			
		-- 	for __,player in pairs(game.players) do
		-- 		local player = _(player)
		-- 		if player:is("valid") and 
		-- 		   player:setting("enableInventoryCleanupHotkey") and 
		-- 		   _(player:logisticSlots()):is("empty") then 

		-- 			setup.addDefaultLogisticSlots(player)
		-- 		end
		-- 	end
		-- end
	end
end

function setup.on_research_finished(event)
	setup.enableLogisticsTab(event.research.force)
end

setup.on_research_reversed = setup.on_research_finished
setup.on_research_started  = setup.on_research_finished

function setup.enableLogisticsTab(force)
	local tech = force.technologies["enable-logistics-tab"]
	if tech and not setup.hasLogisticSlots(force) then
		local enabled = not settings.global["disable-inventory-cleanup"].value
		if tech.researched ~= enabled then tech.researched = enabled end
	end
end

function setup.hasLogisticSlots(force)
	-- Paranoidal: check only the few technologies that unlock logistic requests instead of
	-- reading the effects of every technology on each research start/finish.
	local technologies = force.technologies
	for _,name in ipairs(protocache.logisticRequestTechs()) do
		local tech = technologies[name]
		if tech and tech.researched then return true end
	end

	return false
end

function setup.generateTrashItemList()
	local items = {}
	
	for name,item in pairs(prototypes.item) do
		if not (item.place_result or item.place_as_equipment_result or item.hidden) then -- or item.place_as_tile_result
			local default = defaultTrash[name] or defaultTrash[item.subgroup.name] or defaultTrash[item.group.name]
			
			if default and default ~= "ignore" then
				if item.fuel_categories and not defaultTrash[name] then -- 2.1: fuel_categories (nil when empty) -- fuels default to 2 stacks as desired amount
					items[name] = 2 * item.stack_size
				else
					items[name] = default * item.stack_size
				end
			end
		end
	end
	
	return items
end

function setup.on_load()
	-- Paranoidal: only the player caches and pending distribution events carry metatables;
	-- walking the whole storage on every load is unnecessary.
	metatables.refresh(storage.cache)
	metatables.refresh(storage.distrEvents)
end

return setup
