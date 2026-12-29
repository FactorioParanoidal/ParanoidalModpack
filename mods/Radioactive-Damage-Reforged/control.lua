-- Radiation from carried radioactive items (Beta 8 RadioactiveDamage 0.0.4, reworked for 2.0).
-- Every INTERVAL ticks each radioactive item kind the character carries (main inventory, logistic
-- trash, cursor), plus a uranium ore deposit within ORE_RADIUS, deals DAMAGE once. Each source is a
-- separate hit, as in Beta 8, so the flat part of armor resistances applies per source.
-- Only the carrying character is damaged; the Beta 8 area stream also hit nearby buildings,
-- vehicles and players. Items of every quality count.
-- Other mods register radiating entities through the remote interface "radioactive_damage"
-- (set_source): every character within the radius takes the given damage per second, split over
-- the checks. A Geiger counter (per-player setting) clicks once a second for every character that
-- takes radiation, faster for a higher dose; near an area source it also clicks within hear_radius.

local INTERVAL = 10
local DAMAGE = 1
local DAMAGE_TYPE = "uranium-damage"
local DAMAGE_FORCE = "neutral"
local ORE_RADIUS = 10
local ITEM_NAMES = { "uranium-ore", "uranium-235", "uranium-238", "uranium-fuel-cell", "depleted-uranium-fuel-cell" }
local ORE_NAMES = { "uranium-ore" }
local ITEM_DPS = DAMAGE * 60 / INTERVAL -- dose rate of one carried source, for the Geiger counter
local GEIGER_PERIOD = 60 -- one 1 s clip per period
local GEIGER_LEVELS = { { 1, "rdr-geiger-low" }, { 4, "rdr-geiger-mid" }, { math.huge, "rdr-geiger-high" } }
local GEIGER_SETTING = "rdr-geiger-sound"

local MAIN = defines.inventory.character_main
local TRASH = defines.inventory.character_trash

-- Derived from prototypes only (identical on every peer); rebuilt after each load.
local filters, ores

local function resolve()
	filters = {}
	for _, name in ipairs(ITEM_NAMES) do
		if prototypes.item[name] then
			filters[#filters + 1] = { name = name } -- no quality: matches every quality
		end
	end
	local found = {}
	for _, name in ipairs(ORE_NAMES) do
		local entity = prototypes.entity[name]
		if entity and entity.type == "resource" then found[#found + 1] = name end
	end
	ores = #found > 0 and found or nil
end

local function carries(inventory, filter)
	return inventory ~= nil and inventory.get_item_count_filtered(filter) > 0
end

local function carried_sources(player, character)
	if not filters[1] then return 0 end
	local cursor = player.cursor_stack
	local held = cursor and cursor.valid_for_read and cursor.name or nil
	if not filters[2] and held == filters[1].name then return 1 end
	local main = character.get_inventory(MAIN)
	local trash = character.get_inventory(TRASH)
	-- One empty check instead of a separate filtered query for every missing kind.
	if trash and filters[2] and trash.is_empty() then trash = nil end
	local count = 0
	for index = 1, #filters do
		local filter = filters[index]
		if held == filter.name or carries(main, filter) or (trash and carries(trash, filter)) then
			count = count + 1
		end
	end
	return count
end

local function near_ore(surface, position)
	local x, y = position.x, position.y
	return surface.count_entities_filtered({
		area = { { x - ORE_RADIUS, y - ORE_RADIUS }, { x + ORE_RADIUS, y + ORE_RADIUS } },
		name = ores,
		limit = 1,
	}) > 0
end

-- The public key space includes several emissions from one building. The
-- reverse index removes them together even if no character is being sampled.
local function index_sources()
	local index = storage.source_keys
	if index then return index end
	index = {}
	storage.source_keys = index
	for id, source in pairs(storage.sources or {}) do
		if source.entity and source.entity.valid then
			local registration = script.register_on_object_destroyed(source.entity)
			source.registration = registration
			local keys = index[registration] or {}
			keys[id], index[registration] = true, keys
		else
			storage.sources[id] = nil
		end
	end
	return index
end

local function forget_source(id, registration)
	storage.sources[id] = nil
	local keys = storage.source_keys[registration]
	if not keys then return end
	keys[id] = nil
	if not next(keys) then storage.source_keys[registration] = nil end
end

script.on_event(defines.events.on_object_destroyed, function(event)
	local index = storage.source_keys
	local keys = index and index[event.registration_number]
	if not keys then return end
	for id in pairs(keys) do storage.sources[id] = nil end
	index[event.registration_number] = nil
end)
local function set_source(entity, dps, radius, hear_radius, key)
	if not (entity and entity.valid) then return end
	local index = index_sources()
	local registration = script.register_on_object_destroyed(entity)
	local id = key and registration .. ':' .. tostring(key) or registration
	storage.sources = storage.sources or {}
	if not dps or dps <= 0 or not radius or radius <= 0 then
		forget_source(id, registration)
		return
	end
	local keys = index[registration] or {}
	keys[id], index[registration] = true, keys
	storage.sources[id] = { entity = entity, dps = dps, radius = radius, registration = registration,
		hear_radius = math.max(radius, hear_radius or radius) }
end

remote.add_interface("radioactive_damage", {
	-- entity: LuaEntity; dps: damage per second (0 or nil removes the source); radius: tiles;
	-- hear_radius (optional, >= radius): the Geiger counter clicks there without damage;
	-- key (optional): a second, independent source on the same entity.
	set_source = set_source,
})

-- Dose rate of the area sources at a character (damage per second) and whether one is heard.
local function area_dose(surface, position, sources)
	local dps, heard = 0, false
	-- Consecutive keys may describe different emissions from one building.
	-- Reuse only the distance, never the radii, dose or order of addition.
	local previous, d2
	for id, source in pairs(sources) do
		local entity = source.entity
		if not entity.valid then
			forget_source(id, source.registration)
		else
			if entity ~= previous then
				previous, d2 = entity, nil
				if entity.surface == surface then
					local p = entity.position
					local dx, dy = p.x - position.x, p.y - position.y
					d2 = dx * dx + dy * dy
				end
			end
			if d2 and d2 <= source.hear_radius * source.hear_radius then
				heard = true
				if d2 <= source.radius * source.radius then dps = dps + source.dps end
			end
		end
	end
	return dps, heard
end

local function geiger(player, rate)
	local setting = player.mod_settings[GEIGER_SETTING]
	if setting and not setting.value then return end
	for _, level in ipairs(GEIGER_LEVELS) do
		if rate < level[1] then
			player.play_sound({ path = level[2] })
			return
		end
	end
end

local function irradiate(event)
	if not filters then resolve() end
	if storage.sources and not storage.source_keys then index_sources() end
	local sources = storage.sources
	if sources and next(sources) == nil then sources = nil end
	if not filters[1] and not ores and not sources then return end
	local click = event.tick % GEIGER_PERIOD == 0
	for _, player in pairs(game.connected_players) do
		local character = player.character
		if character and character.valid then
			local count = carried_sources(player, character)
			local dps, heard = 0, false
			if ores or sources then
				-- Complete one character's sample before any damage callbacks.
				local surface, position = character.surface, character.position
				if ores and near_ore(surface, position) then count = count + 1 end
				if sources then dps, heard = area_dose(surface, position, sources) end
			end
			if click and (count > 0 or heard) then geiger(player, count * ITEM_DPS + dps) end
			for _ = 1, count do
				character.damage(DAMAGE, DAMAGE_FORCE, DAMAGE_TYPE)
				-- A synchronous damage handler may leave the old body alive but unowned.
				if not (character.valid and player.valid and player.character == character) then break end
			end
			if dps > 0 and character.valid and player.valid and player.character == character then
				character.damage(dps * INTERVAL / 60, DAMAGE_FORCE, DAMAGE_TYPE)
			end
		end
	end
end

script.on_nth_tick(INTERVAL, irradiate)
