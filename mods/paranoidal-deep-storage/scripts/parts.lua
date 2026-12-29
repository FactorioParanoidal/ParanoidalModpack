-- Hidden entities belong to body records, not to coordinates. Both kinds use
-- the same acquisition, repair and release rules. The index is disposable;
-- rebuild it from saved references on the first part operation after load.
local shared = require "scripts.shared"
local registry = require "scripts.registry"
local M = {}
local claims, part_ids
local clone_tick, clone_donors

function M.expire_clone_proofs(tick)
	if clone_tick and clone_tick ~= tick then clone_tick, clone_donors = nil, nil end
end

function M.note_body_clone(source, destination)
	local tick = game.tick
	M.expire_clone_proofs(tick)
	if not clone_donors then clone_tick, clone_donors = tick, {} end
	clone_donors[destination.unit_number] = source.unit_number
end

local function remember(unit, field, part)
	local ids = part_ids[field]
	local old, id = ids[unit], part and part.valid and part.unit_number or nil
	if old == id then return end
	if old then claims[old] = claims[old] > 1 and claims[old] - 1 or nil end
	if id then claims[id] = (claims[id] or 0) + 1 end
	ids[unit] = id
end

local function index_parts()
	if claims then return end
	claims, part_ids = {}, {powersource = {}, combinator = {}}
	for _, units in ipairs({storage.units, storage.fluid_units}) do
		for _, unit in pairs(units) do
			remember(unit, "powersource", unit.powersource)
			remember(unit, "combinator", unit.combinator)
		end
	end
end

local function replace(unit, field, part)
	index_parts()
	local old = unit[field]
	remember(unit, field, part)
	unit[field] = part
	if old and old ~= part and old.valid and not claims[old.unit_number] then old.destroy() end
end

function M.release(unit)
	replace(unit, "powersource", nil)
	replace(unit, "combinator", nil)
end

-- A restored record may share a helper with an overlapping legacy body.
-- Keep the original and its wires for one owner, repair the other.
function M.separate(unit)
	index_parts()
	for field, ids in pairs(part_ids) do
		local id = ids[unit]
		if id and claims[id] > 1 then replace(unit, field, nil) end
	end
end

local function centered(part, x, y)
	local p = part.position
	return p.x == x and p.y == y
end

-- A clone may arrive before its body. Keep only the native references and IDs
-- needed across ticks. An unrelated takeover must not discard this evidence.
local function defer(part, source, fallback)
	local pending = storage.pds_pending_parts or {}
	storage.pds_pending_parts = pending
	local id = part.unit_number
	if source or not pending[id] then
		pending[id] = {entity=part, tick=game.tick, source=source and source.unit_number, fallback=fallback}
	end
end

local function find_or_create(entity, name, position, original)
	index_parts()
	local surface, quality, force = entity.surface, entity.quality, entity.force_index
	local x, y = position.x or position[1], position.y or position[2]
	local pending = storage.pds_pending_parts
	local part, foreign, exact
	-- A bare find_entity name only includes normal quality in 2.1.
	for _, candidate in ipairs(surface.find_entities_filtered{name=name, position=position}) do
		local id = candidate.unit_number
		if not claims[id] and centered(candidate, x, y) then
			local entry = pending and pending[id]
			if candidate.force_index ~= force then
				foreign = foreign or candidate
			elseif entry and entry.source then
				-- A pending clone is not a spare for another overlapping body.
				if original and original.valid and entry.source == original.unit_number then
					part = candidate
					break
				end
			elseif not exact and candidate.quality.name == quality.name then
				part, exact = candidate, true
				if not original or not pending then break end
			elseif not part then part = candidate end
		end
	end
	if not part then
		-- A foreign-force legacy body can still be awaiting registration in
		-- this same takeover. Give it a chance to keep its original wiring.
		if foreign then defer(foreign) end
		part = surface.create_entity{name=name, position=position, force=entity.force, quality=quality}
	end
	if part then part.destructible = false end
	return part
end

local function install(unit, field, part)
	if field == "combinator" then
		part.operable = false
		unit.previous_total = nil
	else unit.power = nil end -- the new power interface has not been configured
	replace(unit, field, part)
end

-- A refused creation must not lose a consumed packed item or orphan a half
-- built record. Acquire each missing helper independently on the next visit.
local function attach(kind, unit, source)
	local entity = unit.entity
	local power, wire = unit.powersource, unit.combinator
	if not (power and power.valid) then
		power = find_or_create(entity, kind.powersource_name, entity.position, source and source.powersource)
		if power then install(unit, "powersource", power) end
	end
	if not (wire and wire.valid) then
		wire = find_or_create(entity, kind.combinator_name, kind.combinator_position(entity.position), source and source.combinator)
		if wire then install(unit, "combinator", wire) end
	end
	return power, wire
end

function M.register(kind, units, unit, source)
	local entity = unit.entity
	unit.count = 0
	unit.lag_id = math.random(0, shared.update_slots - 1)
	attach(kind, unit, source)
	registry.set(units, entity.unit_number, unit)
	script.register_on_object_destroyed(entity)
	return unit
end

function M.ensure(kind, unit, number, migrating)
	local entity = unit.entity
	if not (entity and entity.valid) then
		kind.forget(number, unit, true)
		return false
	end
	if kind.inventory_id and not (unit.inventory and unit.inventory.valid) then
		unit.inventory = entity.get_inventory(kind.inventory_id)
		-- A detached chest can still be waiting for its slots when another
		-- configuration change renames its lock. Do not skip that epoch.
		if not unit.inventory and not unit.archive_job and not (migrating and unit.buffer_repair) then return false end
	end
	local power, wire = unit.powersource, unit.combinator
	if power and power.valid and wire and wire.valid then return true end
	power, wire = attach(kind, unit)
	unit.previous_total = nil
	if wire and not unit.item then shared.clear_combinator(wire) end
	-- Migration must resolve old names even if a helper cannot be built. Its
	-- final refresh uses the resolved balance, never the old prototype IDs.
	if migrating then return true end
	if power then shared.update_power_usage(unit, kind.total(unit)) end
	return power ~= nil and wire ~= nil
end

function M.prepare_migration(kind, unit, number)
	unit.count = unit.count or 0
	unit.power, unit.power_stacks, unit.power_factor = nil, nil, nil
	M.separate(unit)
	if not M.ensure(kind, unit, number, true) then return false end
	script.register_on_object_destroyed(unit.entity)
	if not unit.lag_id or unit.lag_id >= shared.update_slots then
		unit.lag_id = math.random(0, shared.update_slots - 1)
	end
	return true
end

local function adopt(kind, receiver, field, part)
	part.destructible = false
	install(receiver, field, part)
	if field == "powersource" then
		shared.update_power_usage(receiver, kind.total(receiver))
	else
		-- Keep the new combinator with its cloned circuit connections.
		kind.refresh(receiver, receiver.entity.unit_number)
	end
end

function M.adopt_cloned_part(kind, units, source, destination, position)
	index_parts()
	if claims[destination.unit_number] then return end
	local field = destination.name == kind.powersource_name and "powersource" or "combinator"
	local x, y = position.x or position[1], position.y or position[2]
	local donors = clone_tick == game.tick and clone_donors
	local matched, missing, fallback = nil, 0, nil
	local bodies = destination.surface.find_entities_filtered{name=kind.names, position=position, force=destination.force}
	for _, body in ipairs(bodies) do
		if centered(body, x, y) then
			local id = body.unit_number
			local receiver = units[id]
			if receiver then
				local donor = donors and units[donors[id]]
				if donor and donor[field] == source then
					if matched then return defer(destination, source) end
					matched = receiver
				end
				if not donor and not (receiver[field] and receiver[field].valid) then
					missing, fallback = missing + 1, id
				end
			end
		end
	end
	-- A proven owner takes priority over an unrelated unregistered neighbour.
	-- Never replace a healthy power buffer with the donor's stored charge.
	if matched then
		if field == "combinator" or not (matched[field] and matched[field].valid) then
			if field == "combinator" then donors[matched.entity.unit_number] = nil end
			adopt(kind, matched, field, destination)
		else destination.destroy() end
	else
		-- Even a healthy neighbour may have been found before the actual body.
		defer(destination, source, missing == 1 and fallback or nil)
	end
end

-- A helper-only clone can repair a unique missing slot after all same-tick
-- bodies had first refusal. Never run a forced exchange on the delayed path:
-- it might withdraw stock during a blackout. The next normal visit publishes.
local function repair_deferred(part, id, items, fluids)
	local unit = storage.units[id] or storage.fluid_units[id]
	if not unit then return end
	local entity = unit.entity
	if not entity.valid or entity.surface_index ~= part.surface_index or entity.force_index ~= part.force_index then return end
	local kind = storage.units[id] and items or fluids
	local field = part.name == kind.powersource_name and "powersource" or "combinator"
	if unit[field] and unit[field].valid then return end
	local pos = entity.position
	if field == "combinator" then pos = kind.combinator_position(pos) end
	if not centered(part, pos.x or pos[1], pos.y or pos[2]) then return end
	part.destructible = false
	install(unit, field, part)
	if field == "powersource" then shared.update_power_usage(unit, kind.total(unit))
	else shared.clear_combinator(part) end
end

function M.retire_unclaimed_parts(tick, items, fluids)
	local pending = storage.pds_pending_parts
	if not pending then return end
	index_parts()
	for number, entry in pairs(pending) do
		if entry.tick < tick then
			local part = entry.entity
			if part.valid and not claims[number] then
				if entry.fallback then repair_deferred(part, entry.fallback, items, fluids) end
				if part.valid and not claims[number] then part.destroy() end
			end
			pending[number] = nil
		end
	end
	if not next(pending) then storage.pds_pending_parts = nil end
end

return M
