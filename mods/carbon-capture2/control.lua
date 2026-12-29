-- Carbon Capture: air filter machines stop on clean air and do not waste filters.
--
-- Pollution is stored per chunk, so machines are grouped by chunk: one get_pollution call per
-- chunk, and the machines are written only when the chunk flips between "on" and "off".
-- Hysteresis (start above ON_ABOVE, stop at OFF_AT or below) keeps a chunk from flipping every
-- check near the threshold. Chunks are checked round-robin in SLICES parts, one part every STEP
-- ticks; a small registry may be revisited sooner because the batch size is rounded up.
-- The tick handler is registered only while at least one machine is tracked.
--
-- storage.cc:
--   list[slot]                 dense array of chunk records (swap-remove)
--   surfaces[surface][key]     chunk record by chunk coordinates
--   units[unit_number]         chunk record of a tracked machine
--   cursor                     next slot to check
--   neutral                    index of the neutral force (ruins: not tracked until claimed)
-- chunk record: surface, index (surface index), key, pos (chunk centre), on, slot, ents[unit] = entity

local NAMES = {}
local NAME_SET = {}
local FILTER = {}
for tier = 1, 6 do
	local name = "CW-air-filter-machine-" .. tier
	NAMES[tier] = name
	NAME_SET[name] = true
	FILTER[tier] = { filter = "name", name = name }
end

local ON_ABOVE = 10 -- start when the chunk pollution rises above this
local OFF_AT = 1 -- stop when it falls to this or below (the original single threshold)
local STEP = 10 -- ticks between slices
local SLICES = 6 -- full cycle: STEP * SLICES = 60 ticks, as before

local STATUS = { diode = defines.entity_status_diode.yellow, label = { "cw-air-filter.status-clean-air" } }
local ENTITY_TARGET = defines.target_type.entity
local RUINS = "AbandonedRuins"
local HAS_BEAST = script.active_mods["Paranoidal-Protomolecule-Beast"] ~= nil

local floor, ceil, next = math.floor, math.ceil, next

local S -- storage.cc

local function status_key(entity)
	local status = entity.custom_status
	local label = status and status.label
	return type(label) == "table" and label[1] or false
end

local function lair_holds(entity, key)
	if not HAS_BEAST or entity.force.name ~= "the-beast" then return false end
	-- The lair marks its own cargo separately from ordinary infected machines.
	if key == nil then key = status_key(entity) end
	return key == "the-beast.assimilated"
end

local function apply(entity, on)
	local key = status_key(entity)
	if lair_holds(entity, key) then return end
	local ours = key == STATUS.label[1]
	-- A script hold is shared, not a counted lock. Never release someone else's.
	if entity.disabled_by_script and not ours then return end
	entity.disabled_by_script = not on
	if not on then entity.custom_status = STATUS
	elseif ours then entity.custom_status = nil end
end

local function chunk_key(position)
	return floor(position.x / 32) * 0x40000 + floor(position.y / 32)
end

local function belongs(entity, chunk)
	return entity.valid and entity.surface_index == chunk.index and entity.force_index ~= S.neutral
		and chunk_key(entity.position) == chunk.key
end

local function flip(chunk, on)
	chunk.on = on
	for _, entity in pairs(chunk.ents) do
		if belongs(entity, chunk) then apply(entity, on) end
	end
end

local function uses_pollution(surface)
	local pollutant = surface.pollutant_type
	return pollutant ~= nil and pollutant.name == "pollution"
end

local function sample(chunk, tick, enabled)
	-- Only the pollutant type can be shared. Always sample the actual chunk.
	if enabled == nil then enabled = uses_pollution(chunk.surface) end
	local pollution = enabled and chunk.surface.get_pollution(chunk.pos) or 0
	chunk.pollution, chunk.sample_tick = pollution, tick or game.tick
	return pollution
end

local function check(chunk, tick, enabled)
	local pollution = sample(chunk, tick, enabled)
	if chunk.on then
		if pollution <= OFF_AT then flip(chunk, false); return true end
	elseif pollution > ON_ABOVE then
		flip(chunk, true)
		return true
	end
end

local step

local ticking = false
local function update_tick()
	local needed = S ~= nil and S.list[1] ~= nil
	if needed ~= ticking then
		script.on_nth_tick(STEP, needed and step or nil)
		ticking = needed
	end
end

local function was_on(previous, surface, index, key)
	local chunks = previous and previous.surfaces[index]
	local chunk = chunks and chunks[key]
	if not (chunk and chunk.on and chunk.surface == surface) then return false end
	for _, entity in pairs(chunk.ents) do
		if entity.valid and entity.surface == surface and chunk_key(entity.position) == key
			and entity.force_index ~= S.neutral and not lair_holds(entity) then return true end
	end
	return false
end

local function add(entity, moved, previous)
	local unit = entity.unit_number
	if S.units[unit] or lair_holds(entity) then return end
	if not moved then script.register_on_object_destroyed(entity) end
	local position = entity.position
	local cx, cy = floor(position.x / 32), floor(position.y / 32)
	local key = cx * 0x40000 + cy -- |cy| < 2^17 on any map, so the key is unique
	local index = entity.surface_index
	local chunks = S.surfaces[index]
	if not chunks then
		chunks = {}
		S.surfaces[index] = chunks
	end
	local chunk = chunks[key]
	if not chunk then
		local surface = entity.surface
		local pos = { x = cx * 32 + 16, y = cy * 32 + 16 }
		local list = S.list
		chunk = {
			surface = surface, index = index, key = key, pos = pos, ents = {}, slot = #list + 1,
		}
		local threshold = was_on(previous, surface, index, key) and OFF_AT or ON_ABOVE
		chunk.on = sample(chunk) > threshold
		list[chunk.slot] = chunk
		chunks[key] = chunk
		if chunk.slot == 1 then update_tick() end
	elseif moved then
		check(chunk) -- one fresh destination sample; preserve this chunk's hysteresis
	end
	chunk.ents[unit] = entity
	S.units[unit] = chunk
	apply(entity, chunk.on)
end

local function drop_chunk(chunk)
	local chunks = S.surfaces[chunk.index]
	chunks[chunk.key] = nil
	if next(chunks) == nil then S.surfaces[chunk.index] = nil end
	local list = S.list
	local n = #list
	local last = list[n]
	list[chunk.slot] = last
	last.slot = chunk.slot
	list[n] = nil
	for unit in pairs(chunk.ents) do S.units[unit] = nil end
	if n == 1 then update_tick() end
end

local function remove(unit)
	local chunk = S.units[unit]
	if not chunk then return end
	S.units[unit] = nil
	chunk.ents[unit] = nil
	if next(chunk.ents) == nil then drop_chunk(chunk) end
end

local function relocate(unit, entity)
	local tracked = S.units[unit] ~= nil
	if tracked then remove(unit) end
	if not entity.valid then return end
	if entity.force_index == S.neutral then apply(entity, true)
	else add(entity, tracked) end
end

-- A silent teleport has no event. Rotate through one owner per sampled chunk,
-- not every machine each tick. Rebind only after the dense-list slice is done.
step = function()
	local list, i, moved = S.list, S.cursor
	local n, tick = #list, game.tick
	local last_surface, enabled
	for _ = 1, ceil(n / SLICES) do
		if i > n then i = 1 end
		local chunk = list[i]
		local surface = chunk.surface
		if surface.valid then
			if surface ~= last_surface then
				last_surface, enabled = surface, uses_pollution(surface)
			end
			-- A flip writes to the machines. Start a new read group after it.
			if check(chunk, tick, enabled) then last_surface = nil end
		end
		local entries, last = chunk.ents, chunk.last_unit
		local unit, entity = next(entries, last and entries[last] and last or nil)
		if not unit then unit, entity = next(entries) end
		chunk.last_unit = unit
		if entity and not belongs(entity, chunk) then
			moved = moved or {}
			moved[unit] = entity
		end
		i = i + 1
	end
	S.cursor = i
	if moved then
		for unit, entity in pairs(moved) do relocate(unit, entity) end
	end
end

local function rebuild()
	storage.CW_AirFilterTable = nil -- registry of 9.1.4 and earlier
	local neutral = game.forces.neutral.index
	local previous = storage.cc
	S = { list = {}, surfaces = {}, units = {}, cursor = 1, neutral = neutral }
	storage.cc = S
	for _, surface in pairs(game.surfaces) do
		for _, entity in pairs(surface.find_entities_filtered({ name = NAMES })) do
			if entity.force_index == neutral then
				apply(entity, true) -- the old runtime also switched ruins machines off
			else
				add(entity, false, previous)
			end
		end
	end
	update_tick()
end

local function on_built(event)
	local entity = event.entity or event.destination
	if S and entity and entity.valid and entity.force_index ~= S.neutral then add(entity) end
end

-- Teleport or claim: the machine may no longer belong to its tracked chunk.
local function on_location_changed(event)
	local entity = event.entity
	if not (S and entity and entity.valid and NAME_SET[entity.name]) then return end
	local unit = entity.unit_number
	local chunk = S.units[unit]
	if not chunk or not belongs(entity, chunk) then relocate(unit, entity) end
end

-- The provider generates its event ID for this load. A saved ID may be invalid
-- even when passed to script.on_event only to unsubscribe.
local function subscribe()
	local interface = remote.interfaces[RUINS]
	if not (interface and interface.get_on_entity_force_changed_event) then return end

	local id = remote.call(RUINS, "get_on_entity_force_changed_event")
	if id then script.on_event(id, on_location_changed) end
end

remote.add_interface("carbon-capture2", {
	get_machine_status = function(unit)
		local chunk = S and S.units[unit]
		local entity = chunk and chunk.ents[unit]
		if not (entity and entity.valid) or lair_holds(entity) then
			return { schema_version = 1, availability = "untracked", unit_number = unit }
		end
		local current = entity.surface_index == chunk.index and chunk_key(entity.position) == chunk.key
			and chunk.sample_tick and game.tick - chunk.sample_tick <= STEP * SLICES * 2
		local pollutant = chunk.surface.valid and chunk.surface.pollutant_type
		return { schema_version = 1, availability = current and chunk.sample_tick and "ok" or "stale",
			unit_number = unit, surface_index = chunk.index, chunk_x = floor(chunk.pos.x / 32),
			chunk_y = floor(chunk.pos.y / 32), pollutant = pollutant and pollutant.name,
			pollution = chunk.pollution, sample_tick = chunk.sample_tick, script_gate_enabled = chunk.on,
			start_above = ON_ABOVE, stop_at_or_below = OFF_AT, entity_status = entity.status }
	end,
})

script.on_event(defines.events.script_raised_teleported, on_location_changed, FILTER)

-- A save of 9.1.4 or earlier loaded without a configuration change (same mod version) has no
-- storage.cc yet; storage cannot be written in on_load, so it is rebuilt on the first tick.
local function migrate()
	script.on_event(defines.events.on_tick, nil)
	if not storage.cc then
		rebuild()
		subscribe()
	end
end

-- 2.0: an event filter is allowed only when registering a single event.
for _, id in ipairs({
	defines.events.on_built_entity,
	defines.events.on_robot_built_entity,
	defines.events.on_space_platform_built_entity,
	defines.events.script_raised_built,
	defines.events.script_raised_revive,
	defines.events.on_entity_cloned,
}) do
	script.on_event(id, on_built, FILTER)
end

-- Every way of removal (mined, died, destroy() without raise, fast replace, chunk/surface deletion).
-- The event also comes for objects registered by other mods: only own entity unit numbers match.
script.on_event(defines.events.on_object_destroyed, function(event)
	if S and event.type == ENTITY_TARGET then remove(event.useful_id) end
end)

-- The surface becomes invalid after deletion, before on_object_destroyed of its machines.
script.on_event(defines.events.on_pre_surface_deleted, function(event)
	local chunks = S and S.surfaces[event.surface_index]
	if not chunks then return end
	local drop, moved = {}, {}
	for _, chunk in pairs(chunks) do
		drop[#drop + 1] = chunk
		for unit, entity in pairs(chunk.ents) do
			if entity.valid and entity.surface_index ~= event.surface_index then moved[unit] = entity end
		end
	end
	for i = 1, #drop do drop_chunk(drop[i]) end
	for _, entity in pairs(moved) do
		if entity.force_index ~= S.neutral then add(entity, true) else apply(entity, true) end
	end
end)

script.on_init(function()
	rebuild()
	subscribe()
end)

script.on_load(function()
	S = storage.cc
	if not S then
		script.on_event(defines.events.on_tick, migrate)
	else
		update_tick()
	end
	subscribe()
end)

script.on_configuration_changed(function()
	rebuild()
	subscribe()
end)
