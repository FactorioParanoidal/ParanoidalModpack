-- Workaround for a Factorio 2.1.24 engine bug (reproduced without mods, 2026-11-18): a crafting machine whose
-- recipe turns items into a fluid stops with "Output full" when its fluid output is blocked; the inserters
-- loading it go to sleep. When the fluid leaves, nothing in the machine's item inventory changes, so the engine
-- never wakes them; if their source machine has also stopped (output full), the chain stays stuck until a
-- player touches an inserter. Seen with crusher -> inserters -> liquifier groups.
--
-- Machines with an output fluidbox are checked in turn, each about every INTERVAL ticks. A machine short of
-- an item ingredient and without a finished craft since its previous check gets its inserters checked: an
-- inserter waiting for source items with an empty hand, dropping into this machine, whose pickup target holds
-- a missing ingredient at the recipe quality that its filter lets through, is woken by writing the same drop
-- target again (the engine wakes the inserter; settings and positions stay as they are).
local M = {}

local INTERVAL = 150 -- ticks between two checks of one machine
local STEP = 10 -- ticks between check batches; 15 (turret-deploy) and 60 (burner-pump-status) are taken
local CRAFTER_TYPES = { "assembling-machine", "furnace" }
local SHORTAGE = {
	[defines.entity_status.item_ingredient_shortage] = true,
	[defines.entity_status.no_ingredients] = true,
}
local WAITING = defines.entity_status.waiting_for_source_items
local CRAFTER_INPUT = defines.inventory.crafter_input

-- Prototype caches: rebuilt identically on every client at load, no storage.
local eligible, eligible_names = {}, {}
for name, proto in pairs(prototypes.get_entity_filtered({ { filter = "type", type = CRAFTER_TYPES } })) do
	for _, box in pairs(proto.fluidbox_prototypes or {}) do
		if box.production_type == "output" then
			eligible[name] = true
			eligible_names[#eligible_names + 1] = name
			break
		end
	end
end

-- How far an inserter can stand from the machine it drops into: the longest vector of any inserter (custom
-- vectors of Bob's adjustable inserters reach 3 tiles plus the drop offset) and the inserter's own size.
local function vector_reach(v)
	if not v then return 0 end
	return math.max(math.abs(v.x or v[1] or 0), math.abs(v.y or v[2] or 0))
end
local reach = 0
for _, proto in pairs(prototypes.get_entity_filtered({ { filter = "type", type = "inserter" } })) do
	-- Only the drop target can be this machine. A distant pickup on the
	-- opposite end must not inflate every starved machine's search area.
	local r = vector_reach(proto.inserter_drop_position)
	if proto.allow_custom_vectors then r = math.max(r, 3.5) end
	r = r + math.max(proto.tile_width or 1, proto.tile_height or 1) / 2 + 0.5
	if r > reach then reach = r end
end

-- recipe name -> list of {item, amount}, or false when the recipe does not turn items into a fluid.
local recipe_specs = {}
local function recipe_spec(recipe)
	local name = recipe.name
	local spec = recipe_specs[name]
	if spec ~= nil then return spec end
	spec = false
	local proto = recipe.prototype
	local fluid_out = false
	for _, product in pairs(proto.products) do
		if product.type == "fluid" then fluid_out = true break end
	end
	if fluid_out then
		local items = {}
		for _, ingredient in pairs(proto.ingredients) do
			if ingredient.type == "item" then items[#items + 1] = { ingredient.name, ingredient.amount } end
		end
		if items[1] then spec = items end
	end
	recipe_specs[name] = spec
	return spec
end

local function state()
	local s = storage.paranoidal_fluid_output_wake
	if not s then
		M.sync() -- also covers an existing save after a code-only update without a version bump
		s = storage.paranoidal_fluid_output_wake
	end
	return s
end

local function add(entity)
	if not (entity and entity.valid and eligible[entity.name]) then return end
	local s = state()
	local id = entity.unit_number
	if not id or s.set[id] then return end
	local rec = {e = entity, u = id, s = entity.surface.index, p = entity.position}
	s.set[id] = rec
	s.list[#s.list + 1] = rec
end

function M.sync()
	recipe_specs = {}
	local s = { list = {}, set = {}, pos = 1, woken = 0 }
	storage.paranoidal_fluid_output_wake = s
	if not eligible_names[1] then return end
	for _, surface in pairs(game.surfaces) do
		for _, entity in pairs(surface.find_entities_filtered({ type = CRAFTER_TYPES, name = eligible_names })) do
			add(entity)
		end
	end
end

local function prototype_name(id)
	return type(id) == "string" and id or (id and id.name)
end

-- In 2.1.24 the engine compares quality prototype order, including distinct qualities at the same level.
local filter_quality_order = {}
do
	local index = 0
	for name in pairs(prototypes.quality) do
		index = index + 1
		filter_quality_order[name] = index
	end
end

local function matches_filter(filter, name, quality)
	if type(filter) == "string" then return filter == name and quality == "normal" end
	if filter.name and prototype_name(filter.name) ~= name then return false end
	if not filter.quality then return true end

	local wanted = prototype_name(filter.quality)
	local comparator = filter.comparator or "="
	if comparator == "=" then return quality == wanted end
	if comparator == "≠" or comparator == "!=" then return quality ~= wanted end

	local a, b = filter_quality_order[quality], filter_quality_order[wanted]
	if not (a and b) then return false end
	if comparator == ">" then return a > b end
	if comparator == "<" then return a < b end
	if comparator == "≥" or comparator == ">=" then return a >= b end
	if comparator == "≤" or comparator == "<=" then return a <= b end
	return false
end

-- A filter slot costs a native lookup. Read each at most once per inserter,
-- lazily, even if several ingredients are missing. Never reuse live filters
-- across inserters or calls to wake.
local function can_supply(inserter, output, need, count, item)
	local slots = inserter.use_filters and inserter.filter_slot_count
	local blacklist = slots and inserter.inserter_filter_mode == "blacklist"
	local filters, seen
	if slots and count > 1 then filters, seen = {}, 0 end
	for n = 1, count do
		local name = need[n]
		local allowed = true
		if slots then
			allowed = blacklist
			for i = 1, slots do
				local filter
				if filters and i <= seen then
					filter = filters[i]
				else
					filter = inserter.get_filter(i)
					if filters then filters[i], seen = filter, i end
				end
				if filter and matches_filter(filter, name, item.quality) then
					allowed = not blacklist
					break
				end
			end
		end
		if allowed then
			item.name = name
			if output.get_item_count(item) > 0 then return true end
		end
	end
	return false
end

local function wake(inserter, machine)
	inserter.drop_target = machine
end

-- Private to the synchronous tick pass. Only names and coordinates survive;
-- no inventory, entity, position snapshot or count is retained.
local need, filter = {}, {}
local probe = {type = "inserter", area = {{0, 0}, {0, 0}}}
local function check(s, rec)
	local machine = rec.e
	if not SHORTAGE[machine.status] then
		rec.f = nil
		return
	end
	local finished = machine.products_finished
	if rec.f ~= finished then -- crafted since the previous check, or just started waiting
		rec.f = finished
		return
	end
	local recipe, quality = machine.get_recipe()
	if not recipe then return end
	local spec = recipe_spec(recipe)
	if not spec then return end
	local input = machine.get_inventory(CRAFTER_INPUT)
	if not input then return end
	local q = quality and quality.name or "normal"
	local count = 0
	filter.quality = q
	for _, item in ipairs(spec) do
		filter.name = item[1]
		if input.get_item_count(filter) < item[2] then
			count = count + 1
			need[count] = filter.name
		end
	end
	if count == 0 then return end
	local box = machine.bounding_box
	local lo, hi = probe.area[1], probe.area[2]
	lo[1], lo[2] = box.left_top.x - reach, box.left_top.y - reach
	hi[1], hi[2] = box.right_bottom.x + reach, box.right_bottom.y + reach
	for _, inserter in pairs(machine.surface.find_entities_filtered(probe)) do
		if inserter.status == WAITING and inserter.drop_target == machine and not inserter.held_stack.valid_for_read then
			local source = inserter.pickup_target
			local output = source and source.valid and source.get_output_inventory()
			if output and can_supply(inserter, output, need, count, filter) then
				if pcall(wake, inserter, machine) then s.woken = s.woken + 1 end
			end
		end
	end
end

-- A machine replaced without a build event (production modes of ic-more-qualities swap with raise_built =
-- false) is picked up at the position of the old one.
local function replaced(rec)
	local surface = game.get_surface(rec.s)
	if not surface then return end
	for _, entity in pairs(surface.find_entities_filtered({ position = rec.p, type = CRAFTER_TYPES })) do
		add(entity)
	end
end

local function step()
	local s = state()
	local list = s.list
	local n = #list
	if n == 0 then return end
	local count = math.ceil(n * STEP / INTERVAL)
	local pos = s.pos
	local dropped
	for _ = 1, count do
		if pos > n then pos = 1 end
		local rec = list[pos]
		if rec.e.valid then
			check(s, rec)
			pos = pos + 1
		else
			s.set[rec.u] = nil
			list[pos] = list[n]
			list[n] = nil
			n = n - 1
			dropped = dropped or {}
			dropped[#dropped + 1] = rec
			if n == 0 then break end
		end
	end
	s.pos = pos
	if dropped then
		for _, rec in ipairs(dropped) do replaced(rec) end
	end
end

-- Keep the earlier zzz handlers of the shared events, as the neighbouring modules do.
local function on(event, handler)
	local previous = script.get_event_handler(event)
	script.on_event(event, function(e)
		if previous then previous(e) end
		handler(e)
	end)
end

-- Dolly can move a tracked machine and IC can replace it before the next check.
-- Keep the replacement locator current without polling positions on the hot path.
local function moved(event)
    local e = event.moved_entity or event.entity
    if not (e and e.valid and eligible[e.name]) then return end
    local s, id = state(), e.unit_number
    if not id then return end
    local rec = s.set[id]
    if not rec then add(e); return end
    if rec == true then
        -- Old saves used a membership flag. Promote all old entries on the
        -- first movement, never inside on_load or on each Dolly operation.
        for _, row in ipairs(s.list) do s.set[row.u] = row end
        rec = s.set[id]
    end
    if type(rec) == "table" and rec.e == e then rec.s, rec.p = e.surface.index, e.position end
end

local dolly_event
function M.register_dolly()
    local iface = remote.interfaces["PickerDollies"]
    if not (iface and iface.dolly_moved_entity_id) then return end
    local event = remote.call("PickerDollies", "dolly_moved_entity_id")
    if event and event ~= dolly_event then
        on(event, moved)
        dolly_event = event
    end
end

function M.install()
	local entities = require("controls.entity-events")
	local filters = {}
	for _, kind in ipairs(CRAFTER_TYPES) do filters[#filters + 1] = {filter = "type", type = kind} end
	local function built(e) add(e.destination or e.entity) end
	entities.built(built, filters)
	entities.on(defines.events.on_entity_cloned, built, filters)
	on(defines.events.script_raised_teleported, moved)
	script.on_nth_tick(STEP, step)
	-- Read-only numbers for tests and diagnostics.
	remote.add_interface("paranoidal_fluid_output_wake", {
		stats = function()
			local s = storage.paranoidal_fluid_output_wake
			return { machines = s and #s.list or 0, woken = s and s.woken or 0, reach = reach, interval = INTERVAL }
		end,
	})
end

return M
