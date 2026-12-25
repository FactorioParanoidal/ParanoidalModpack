-- Legacy helper API only. No handlers, automatic migrations or world changes on require.
local migration = {}
local member = defines.logistic_member_index
local inventory_types = {"container", "logistic-container", "assembling-machine", "furnace",
	"inserter", "splitter", "transport-belt", "underground-belt", "item-entity", "character",
	"cargo-wagon", "loader", "loader-1x1", "logistic-robot", "construction-robot"}
local on_line = {splitter = true, ["transport-belt"] = true, ["underground-belt"] = true,
	loader = true, ["loader-1x1"] = true}

local function item_name(id)
	if type(id) == "string" then return id end
	return id and id.name
end

local function renamed_filter(filter, replacements)
	if not filter then return end
	if type(filter) == "string" then return replacements[filter] end
	local name = replacements[item_name(filter.name)]
	if name then return {name = name, quality = filter.quality, comparator = filter.comparator} end
end

local function splitter_filter(entity, replacements)
	local filter = renamed_filter(entity.splitter_filter, replacements)
	if filter then
		local priority = entity.splitter_output_priority
		entity.splitter_filter = filter
		if entity.splitter_output_priority ~= priority then entity.splitter_output_priority = priority end
	end
end

local function visit_sections(point, visit)
	if not point then return end
	for i = 1, point.sections_count do
		local section = point.get_section(i)
		if section and section.is_manual then
			for slot = 1, section.filters_count do
				local filter = section.get_slot(slot)
				local signal = filter and filter.value
				if type(signal) == "table" and (not signal.type or signal.type == "item") and signal.name then
					visit(section, slot, filter, signal)
				end
			end
		end
	end
end

-- Only simple stacks are replaceable without reconstructing additional state.
-- Never remove a source stack to make room for a potentially rejected target.
local function replace_items(replacements)
	local complete = true
	local function stack_at(stack)
		if not (stack and stack.valid and stack.valid_for_read) then return end
		local name = replacements[stack.name]
		if not name then return end
		local target = prototypes.item[name]
		if stack.type ~= "item" or target.type ~= "item" or stack.count > target.stack_size then
			complete = false
			return
		end
		local grade, spoil = stack.quality.name, stack.spoil_percent
		if spoil > 0 and target.get_spoil_ticks(grade) == 0 then complete = false; return end
		local next_stack = {name = name, count = stack.count, quality = grade, health = stack.health, spoil_percent = spoil}
		if not (stack.can_set_stack(next_stack) and stack.set_stack(next_stack)) then complete = false end
	end
	local function request(section, slot, filter, signal)
		local name = replacements[signal.name]
		if not name then return end
		-- Retain quality, comparator, import location, delivery and trash limits.
		signal.name, signal.type = name, "item"
		local collision = section.set_slot(slot, filter)
		if collision then complete = false end
	end
	for _, surface in pairs(game.surfaces) do
		for _, entity in ipairs(surface.find_entities_filtered{type = inventory_types}) do
			local kind = entity.type
			if kind == "item-entity" then
				stack_at(entity.stack)
			elseif on_line[kind] then
				for line = 1, entity.get_max_transport_line_index() do
					for _, row in ipairs(entity.get_transport_line(line).get_detailed_contents()) do stack_at(row.stack) end
				end
				if kind == "splitter" then splitter_filter(entity, replacements) end
			elseif kind == "inserter" then
				stack_at(entity.held_stack)
			elseif kind == "logistic-container" then
				if entity.prototype.logistic_mode == "storage" then
					local filter = entity.storage_filter
					local name = filter and replacements[item_name(filter.name)]
					if name then entity.storage_filter = {name = name, quality = filter.quality} end
				end
				visit_sections(entity.get_logistic_point(member.logistic_container), request)
			elseif kind == "character" then
				visit_sections(entity.get_logistic_point(member.character_requester), request)
			end
			if kind == "inserter" or kind == "loader" or kind == "loader-1x1" then
				for i = 1, entity.filter_slot_count do
					local filter = renamed_filter(entity.get_filter(i), replacements)
					if filter then entity.set_filter(i, filter) end
				end
			end
			if entity.valid then
				for i = 1, entity.get_max_inventory_index() do
					local inv = entity.get_inventory(i)
					if inv and inv.valid then
						local filtered = inv.supports_filters()
						for slot = 1, #inv do
							if filtered then
								local filter = renamed_filter(inv.get_filter(slot), replacements)
								if filter and not inv.set_filter(slot, filter) then complete = false end
							end
							stack_at(inv[slot])
						end
					end
				end
			end
		end
	end
	for _, player in pairs(game.players) do stack_at(player.cursor_stack) end
	if not complete then log("Yuoki: unresolved item stacks or filters left for manual recovery") end
	return complete
end

function migration.global_replace_item(old, new)
	if old == new then return true end
	if not prototypes.item[new] then log("Yuoki: missing item " .. tostring(new)); return false end
	return replace_items({[old] = new})
end

-- Resolve chains once, so duplicate visits to a shared line or request group
-- are idempotent and a cycle cannot change a different item on each visit.
function migration.bulk_replace(mapping)
	local replacements, complete = {}, true
	for old, target in pairs(mapping) do
		if old ~= target then
			local seen = {[old] = true}
			while mapping[target] and mapping[target] ~= target and not seen[target] do
				seen[target] = true
				target = mapping[target]
			end
			if seen[target] or not prototypes.item[target] then
				log("Yuoki: unresolved replacement for " .. old)
				complete = false
			else
				replacements[old] = target
			end
		end
	end
	if next(replacements) and not replace_items(replacements) then complete = false end
	migration.remove_unknown_ghosts()
	return complete
end

function migration.fix_splitters(old, new)
	if old == new or not prototypes.item[new] then return end
	local replacements = {[old] = new}
	for _, surface in pairs(game.surfaces) do
		for _, splitter in ipairs(surface.find_entities_filtered{type = "splitter"}) do
			splitter_filter(splitter, replacements)
		end
	end
end

local fluid_types = {"pipe", "pipe-to-ground", "storage-tank", "assembling-machine", "furnace",
	"generator", "boiler", "pump", "fluid-wagon", "offshore-pump"}

function migration.global_replace_fluid(old, new)
	if old == new then return true end
	local target = prototypes.fluid[new]
	if not target then log("Yuoki: missing fluid " .. tostring(new)); return false end
	local complete = true
	local function replace(entity, i, segment)
		local read, write, filter, capacity
		if segment then
			read, write = entity.get_fluid_segment_fluid, entity.set_fluid_segment_fluid
			filter, capacity = entity.get_fluid_segment_filter, entity.get_fluid_segment_capacity
		else
			read, write = entity.get_fluid, entity.set_fluid
			filter, capacity = entity.get_fluid_filter, entity.get_fluid_capacity
		end
		local fluid = read(i)
		if not fluid or fluid.name ~= old then return end
		local locked = filter(i)
		if (locked and locked.name ~= new) or fluid.amount > capacity(i)
			or fluid.temperature < target.default_temperature or fluid.temperature > target.max_temperature then
			complete = false
			return
		end
		local set = write(i, {name = new, amount = fluid.amount, temperature = fluid.temperature})
		if set ~= fluid.amount then
			complete = false
			if write(i, fluid) ~= fluid.amount then error("Yuoki: cannot restore fluid " .. old) end
		end
	end
	for _, surface in pairs(game.surfaces) do
		local seen = {}
		for _, entity in ipairs(surface.find_entities_filtered{type = fluid_types}) do
			for i = 1, entity.fluids_count do
				if entity.has_fluid_segment(i) then
					local id = entity.get_fluid_segment_id(i)
					if not seen[id] then seen[id] = true; replace(entity, i, true) end
				else
					replace(entity, i, false)
				end
			end
		end
	end
	if not complete then log("Yuoki: some " .. old .. " could not be replaced without loss") end
	return complete
end

function migration.remove_unknown_ghosts()
	local function clear_missing_item(section, slot, _, signal)
		-- Absence from the item dictionary says nothing about a fluid or virtual signal.
		if signal.type == "item" and not prototypes.item[signal.name] then section.clear_slot(slot) end
	end
	for _, surface in pairs(game.surfaces) do
		for _, ghost in ipairs(surface.find_entities_filtered{type = {"entity-ghost", "tile-ghost"}}) do
			if ghost.valid and not ghost.ghost_prototype then ghost.destroy() end
		end
		for _, entity in ipairs(surface.find_entities_filtered{type = "constant-combinator"}) do
			visit_sections(entity.get_control_behavior(), clear_missing_item)
		end
	end
end

return migration
