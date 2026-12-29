-- Runtime of the turret ranks. Paranoidal fork of HeroTurretRedux 1.0.38: rank rules of
-- heroturrets 9.1.11 (Beta 8) plus the 2.0 features of Redux (wires, circuit behaviour, priority
-- targets, quality, base-turret ghosts and blueprints).
--
-- Load: a turret's rank is checked only when that turret is the cause of a death. Every event is
-- registered once, with native filters, so trees, rocks, buildings and other deaths never reach
-- Lua. Ranked prototypes and startup settings are read once when the script loads.
local util = heroturrets.util
local D = heroturrets.defines

local M = {}

local TURRET_TYPES = {"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}
local MAX_COUNTER = 4294967295

local startup = settings.startup
local kill_multiplier = {
	["ammo-turret"] = startup["heroturrets-setting-ammo-turret-kill-multiplier"].value,
	["fluid-turret"] = startup["heroturrets-setting-fluid-turret-kill-multiplier"].value,
	["electric-turret"] = startup["heroturrets-setting-electric-turret-kill-multiplier"].value,
	["artillery-turret"] = startup["heroturrets-setting-artillery-turret-kill-multiplier"].value,
}
local exact_counter = startup["heroturrets-kill-counter"].value == "Exact"
local damage_counter = startup["heroturrets-damage-counter"].value == "On"
local rank_by_damage = startup["heroturrets-allow-damage"].value == "Enabled"
local max_health_on_rank = startup["heroturrets-max-health-on-rank"].value

---------------------------------------------------------------------------------------------------
-- Rank tables
---------------------------------------------------------------------------------------------------
local rank_count = #util.get_rank_names()

-- Beta 8: linear table from the first to the last reference value over all ranks.
local function spread(first, last)
	local diff = (last - first) / rank_count
	if diff <= 0 then return nil end
	local result, current = {}, first
	for k = 1, rank_count - 1 do
		result[k] = current
		current = math.floor(current + diff)
	end
	result[rank_count] = last
	return result
end

local function custom_table(enabled, csv)
	if not enabled then return nil end
	csv = util.local_trim(csv or "")
	if csv == "" then return nil end
	local parsed = util.parseCustomRankTable(csv)
	if not parsed or #parsed == 0 then
		log("HeroTurretRedux: custom rank table is invalid, using the default one: " .. csv)
		return nil
	end
	if #parsed == rank_count then return parsed end
	return spread(parsed[1], parsed[#parsed])
end

local function rank_table(reference, use_custom, csv)
	local result = rank_count == #reference and reference or spread(reference[1], reference[#reference])
	return custom_table(use_custom, csv) or result
end

local kill_table = rank_table(D.turret_levelup_kills,
	startup["heroturrets-use-csv-kills"].value, startup["heroturrets-csv-kill"].value)
local damage_table = rank_table(D.turret_levelup_damage,
	startup["heroturrets-use-csv-damage"].value, startup["heroturrets-csv-damage"].value)
local top_rank = math.min(#kill_table, #damage_table)

---------------------------------------------------------------------------------------------------
-- Ranked prototypes: name -> {rank, base}; base -> {[rank] = ranked name}
---------------------------------------------------------------------------------------------------
local ranked, ladders = {}, {}
for name in pairs(prototypes.get_entity_filtered({{filter = "type", type = TURRET_TYPES}})) do
	local rank, base = string.match(name, "^hero%-turret%-(%d+)%-for%-(.+)$")
	if rank then
		rank = tonumber(rank)
		ranked[name] = {rank = rank, base = base}
		local ladder = ladders[base]
		if not ladder then
			ladder = {}
			ladders[base] = ladder
		end
		ladder[rank] = name
	end
end
M.ranked = ranked

-- All inputs are startup values. The death being handled counts as one kill;
-- the placement floor below deliberately uses the unadjusted requirement.
local promotions = {}
if next(ladders) then
	for _, kind in ipairs(TURRET_TYPES) do
		if kind ~= "artillery-turret" or startup["heroturrets-allow-artillery-turrets"].value then
			local multiplier = kill_multiplier[kind]
			local kills, damage = {}, rank_by_damage and {} or nil
			local next_gate = true
			for i = 1, top_rank do
				kills[i] = kill_table[i] * multiplier - 1
				if damage then
					damage[i] = damage_table[i] * multiplier
					-- A custom damage ladder can jump over a more expensive rank.
					-- Kills-only always retains the original next-rank gate.
					if i > 1 and (kills[i] < kills[i-1] or damage[i] < damage[i-1]) then next_gate = false end
				end
			end
			promotions[kind] = {kills = kills, damage = damage, next_gate = next_gate}
		end
	end
end

-- Runtime-global settings, read lazily and refreshed on change (same on every peer).
local allow_ghost_rank, allow_blueprint_rank
local function runtime_settings()
	if allow_ghost_rank == nil then
		allow_ghost_rank = settings.global["heroturrets-allow-ghost-rank"].value
		allow_blueprint_rank = settings.global["heroturrets-allow-blueprint-rank"].value
	end
end

local function state()
	local s = storage.heroturrets
	if not s then
		s = {}
		storage.heroturrets = s
	end
	s.dying_targets = s.dying_targets or {}
	return s
end

---------------------------------------------------------------------------------------------------
-- Turret replacement
---------------------------------------------------------------------------------------------------
-- Priority targets of a turret or a turret ghost, by index. No upper bound: the zzzparanoidal panel "Priority by
-- groups" fills lists of a few thousand entries (was cut at 1000).
local function priority_targets(entity)
	-- The native array preserves the whole list in one read. Older ghosts may
	-- only expose indexed access; artillery has no priority editor at all.
	if entity.type ~= 'entity-ghost' then
		if entity.type == 'artillery-turret' then return {} end
		return entity.priority_targets
	end
	local targets = {}
	local index = 1
	while true do
		local ok, target = pcall(entity.get_priority_target, index)
		if not ok or not target then break end
		targets[index] = target
		index = index + 1
	end
	return targets
end

local function restore_targets(entity, targets)
	for index, target in pairs(targets) do
		if target.valid then pcall(entity.set_priority_target, index, target) end
	end
end

-- Wires: {connector id -> {{target, origin}}}. Ghosts are read the same way.
local function wire_connections(entity)
	local result = {}
	local ok, connectors = pcall(entity.get_wire_connectors, false)
	if not ok or not connectors then return result end
	for id, connector in pairs(connectors) do
		if connector.connection_count > 0 then
			local list = {}
			for _, connection in pairs(connector.connections) do
				list[#list + 1] = {target = connection.target, origin = connection.origin}
			end
			result[id] = list
		end
	end
	return result
end

local function restore_wires(entity, wires)
	if not next(wires) then return end
	local ok, connectors = pcall(entity.get_wire_connectors, true)
	if not ok or not connectors then return end
	for id, list in pairs(wires) do
		local connector = connectors[id]
		if connector then
			for _, connection in pairs(list) do
				local peer, origin = connection.target, connection.origin
				if peer.valid and not connector.is_connected_to(peer, origin) and not connector.connect_to(peer, false, origin) then
					log('HeroTurretRedux: could not reconnect ' .. entity.name .. ' on connector ' .. id)
				end
			end
		end
	end
end

local function control_settings(entity)
	local behaviour = entity.get_control_behavior()
	if not behaviour then return nil end
	local data = {
		circuit_enable_disable = behaviour.circuit_enable_disable,
		circuit_condition = behaviour.circuit_condition,
		connect_to_logistic_network = behaviour.connect_to_logistic_network,
		logistic_condition = behaviour.logistic_condition,
		read_ammo = behaviour.read_ammo,
	}
	if entity.type ~= "artillery-turret" then
		data.set_priority_list = behaviour.set_priority_list
		data.set_ignore_unlisted_targets = behaviour.set_ignore_unlisted_targets
		data.ignore_unlisted_targets_condition = behaviour.ignore_unlisted_targets_condition
	end
	return data
end

local function restore_control(entity, data)
	if not data then return end
	local behaviour = entity.get_or_create_control_behavior()
	if not behaviour then return end
	for key, value in pairs(data) do behaviour[key] = value end
end

local function fluid_matches(actual, expected)
	return actual and actual.name == expected.name and actual.amount == expected.amount
		and actual.temperature == expected.temperature
end

local function carried_fluids(entity)
	local result = {}
	if entity.type == "fluid-turret" then
		-- Index 1 is the pipe input, the internal ammunition is a separate storage.
		for i = 1, entity.fluids_count do
			local fluid = entity.get_fluid(i)
			if fluid and fluid.amount > 0 then result[i] = fluid end
		end
	end
	return result
end

local function transfer_fluids(entity, new_entity, fluids, removed)
	for i, fluid in pairs(fluids) do
		if new_entity.type ~= "fluid-turret" or i > new_entity.fluids_count
			or new_entity.get_fluid_capacity(i) < fluid.amount or new_entity.get_fluid(i)
			or not fluid_matches(entity.get_fluid(i), fluid) then return false end
	end
	for i, fluid in pairs(fluids) do
		local before = entity.get_fluid_segment_fluid(i) or fluid
		local taken = entity.clear_fluid(i)
		if taken then removed[i] = {fluid=taken, before=before} end
		if not fluid_matches(taken, fluid) then return false end
		local accepted = new_entity.set_fluid(i, taken)
		if accepted ~= fluid.amount or not fluid_matches(new_entity.get_fluid(i), fluid) then return false end
	end
	return true
end

local function restore_fluids(entity, removed)
	-- The input can share a segment. Removing the temporary turret may
	-- already have redistributed some fluid. Never write an untouched box
	-- or reconstruct the whole preflight snapshot over a live network.
	for i, receipt in pairs(removed) do
		local fluid, before = receipt.fluid, receipt.before
		local live = entity.get_fluid_segment_fluid(i) or entity.get_fluid(i)
		local missing = math.min(fluid.amount, math.max(0, before.amount - (live and live.amount or 0)))
		if before.name ~= fluid.name or (live and live.name ~= fluid.name)
			or (missing > 0 and entity.add_fluid(i, {name=fluid.name, amount=missing, temperature=fluid.temperature}) ~= missing) then
			log('HeroTurretRedux: incomplete fluid rollback for ' .. entity.name .. ', storage ' .. i)
		end
	end
end

local function ammo_inventory(entity)
	if entity.type == 'artillery-turret' then return entity.get_inventory(defines.inventory.artillery_turret_ammo) end
	if entity.type == 'ammo-turret' then return entity.get_inventory(defines.inventory.turret_ammo) end
end

local function release_ammo(buffer, inventory, surface, position, force)
	if not buffer then return end
	for i = 1, #buffer do
		local stack = buffer[i]
		if stack.valid_for_read then
			if inventory and inventory.valid then
				if i <= #inventory then inventory[i].transfer_stack(stack) end
				-- A change of rank may shrink/restrict a slot. Try other legal slots
				-- with the actual magazine, retaining quality and rounds remaining.
				for j = 1, #inventory do
					if not stack.valid_for_read then break end
					if j ~= i then inventory[j].transfer_stack(stack) end
				end
			end
			if stack.valid_for_read and surface.valid and not surface.platform then
				local drops = surface.spill_item_stack{position=position, stack=stack,
					force=force.valid and force or nil, drop_full_stack=true,
					allow_belts=false, use_start_position_on_failure=true}
				local delivered = 0
				for _, drop in ipairs(drops) do
					local native = drop.valid and drop.stack
					if native and native.valid_for_read and native.name == stack.name and native.quality == stack.quality then
						delivered = delivered + native.count
					end
				end
				if delivered >= stack.count then stack.clear()
				elseif delivered > 0 then stack.count = stack.count - delivered end
			end
		end
	end
	if buffer.is_empty() then buffer.destroy(); return end
	local s = state()
	s.ammo_conflicts = s.ammo_conflicts or {}
	s.ammo_conflicts[#s.ammo_conflicts + 1] = {inventory=buffer, position=position, tick=game.tick,
		surface=surface.valid and surface.index or nil, force=force.valid and force.index or nil}
	log('HeroTurretRedux: unconfirmed ammunition retained in storage.heroturrets.ammo_conflicts')
end

-- Only synchronous callbacks can see a pending replacement. A raised build
-- must not seed approximate counters over the exact ones being transferred.
local replacing, retiring = {}, {}

-- Narrow handoff to the priority panel during the synchronous build event.
function M.replacement_source(unit)
	return replacing[unit]
end

local function publish(entity, old_unit, deploy)
	local id = entity.unit_number
	replacing[id] = old_unit
	if deploy then remote.call('paranoidal_turret_deploy', 'skip_next', entity.name, id) end
	local ok, failure = pcall(script.raise_script_built, {entity=entity})
	replacing[id] = nil
	if deploy then remote.call('paranoidal_turret_deploy', 'skip_next', nil, id) end
	if not ok then error(failure, 0) end
end

-- Replaces a turret by another prototype at the same place. Ammo stacks (with partial magazines and
-- quality), health, wires, circuit settings and priority targets are kept. keep_counters = false
-- resets kills and damage (demotion). new_direction (optional) turns the new turret (zzzparanoidal turret rotation).
local function replace_turret(entity, new_name, keep_counters, new_direction)
	if not entity.can_be_destroyed() then return nil end
	local old_unit = entity.unit_number
	if retiring[old_unit] or replacing[old_unit] then return nil end
	local surface, position, force = entity.surface, entity.position, entity.force
	local function at_site(target)
		if not (target.valid and surface.valid and force.valid and target.surface == surface and target.force == force) then return false end
		local p = target.position
		return p.x == position.x and p.y == position.y
	end
	local direction, orientation, quality = new_direction or entity.direction, entity.orientation, entity.quality
	local health, max_health = entity.health, entity.max_health
	local kills, damage = entity.kills, entity.damage_dealt
	local last_user = entity.last_user
	local charge = entity.electric_buffer_size and entity.energy
	local promote = keep_counters and entity.name ~= new_name
	local upgrade, upgrade_quality = entity.get_upgrade_target()
	local deconstruct = entity.to_be_deconstructed()
	-- zzzparanoidal turret deployment: a working turret stays working after the replacement;
	-- a still deploying one gets the full delay again.
	local deployment = remote.interfaces['paranoidal_turret_deploy']
	local deploy = not entity.disabled_by_script and deployment and deployment.skip_next
	local ignore_unprioritised = nil
	if entity.type ~= "artillery-turret" then ignore_unprioritised = entity.ignore_unprioritised_targets end
	local targets = priority_targets(entity)
	local wires = wire_connections(entity)
	local control = control_settings(entity)

	-- Script creation (without fast_replace) can overlap the original. Do not publish
	-- the new entity or touch the original until creation succeeds: nil is a safe no-op.
	local fluids = carried_fluids(entity)
	local new_entity = surface.create_entity({
		name = new_name, position = position, force = force, direction = direction,
		orientation = orientation, quality = quality, raise_built = false,
		create_build_effect_smoke = false,
	})
	if not (new_entity and new_entity.valid) then return nil end
	local removed = {}
	local function rollback()
		if at_site(new_entity) and new_entity.destroy() and at_site(entity) then restore_fluids(entity, removed) end
	end
	if not transfer_fluids(entity, new_entity, fluids, removed) then
		rollback()
		return nil
	end

	local ammo, buffer = ammo_inventory(entity), nil
	local dest = ammo_inventory(new_entity)
	if ammo and dest then
		if ammo.supports_filters() and dest.supports_filters() then
			for i = 1, math.min(#ammo, #dest) do
				local filter = ammo.get_filter(i)
				if filter then dest.set_filter(i, filter) end
			end
		end
		if ammo.supports_bar() and dest.supports_bar() then dest.set_bar(math.min(ammo.get_bar(), #dest+1)) end
	end
	if ammo and not ammo.is_empty() then
		buffer = game.create_inventory(#ammo)
		for i = 1, #ammo do
			if ammo[i].valid_for_read then buffer[i].transfer_stack(ammo[i]) end
			if ammo[i].valid_for_read then
				rollback()
				release_ammo(buffer, ammo, surface, position, force)
				return nil
			end
		end
	end
	if health ~= max_health and not (promote and max_health_on_rank) then
		new_entity.health = math.min(health, new_entity.max_health)
	end
	if charge then new_entity.energy = math.min(charge, new_entity.electric_buffer_size or charge) end
	if entity.type == 'artillery-turret' then new_entity.artillery_auto_targeting = entity.artillery_auto_targeting end
	new_entity.destructible, new_entity.minable_flag, new_entity.operable = entity.destructible, entity.minable_flag, entity.operable
	if not entity.rotatable then new_entity.rotatable = false end
	new_entity.kills = keep_counters and kills or 0
	new_entity.damage_dealt = keep_counters and damage or 0
	restore_targets(new_entity, targets)
	if ignore_unprioritised ~= nil then new_entity.ignore_unprioritised_targets = ignore_unprioritised end
	restore_control(new_entity, control)
	if last_user then new_entity.last_user = last_user end

	-- A raised destroy listener can invoke turn/demote on either body.
	local new_unit = new_entity.unit_number
	retiring[old_unit], retiring[new_unit] = true, true
	local destroyed = entity.destroy({raise_destroy = true})
	retiring[old_unit], retiring[new_unit] = nil, nil
	if not destroyed then
		rollback()
		release_ammo(buffer, at_site(entity) and ammo or nil, surface, position, force)
		return nil
	end
	if not at_site(new_entity) then
		release_ammo(buffer, nil, surface, position, force)
		return nil, 'removed-on-destroy'
	end
	release_ammo(buffer, dest, surface, position, force)
	restore_wires(new_entity, wires)
	-- After the original has gone a listener can also retire the replacement;
	-- report that distinct outcome and never try to rebuild another copy.
	publish(new_entity, old_unit, deploy)
	if not at_site(new_entity) then return nil, 'removed-on-build' end
	if deconstruct then new_entity.order_deconstruction(force)
	elseif upgrade and upgrade.valid and (upgrade.name ~= new_name or upgrade_quality ~= quality) then
		new_entity.order_upgrade{force=force, target={name=upgrade.name, quality=upgrade_quality}}
	end
	-- The order itself may run a synchronous listener that moves the body.
	if not at_site(new_entity) then return nil, 'removed-on-order' end
	return new_entity
end
M.replace_turret = replace_turret

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------
-- Beta 8: the highest rank whose threshold (x type multiplier, minus the kill being counted) is met.
local function check_rank(turret, thresholds)
	local name = turret.name
	local info = ranked[name]
	local current = info and info.rank or 0
	if current >= top_rank then return end
	local ladder = ladders[info and info.base or name]
	if not ladder then return end
	local need_kills, need_damage = thresholds.kills, thresholds.damage
	local kills = turret.kills
	local damage = need_damage and turret.damage_dealt or 0
	local first = current + 1
	if thresholds.next_gate and kills < need_kills[first] and (not need_damage or damage < need_damage[first]) then return end
	for rank = top_rank, first, -1 do
		if kills >= need_kills[rank] or (need_damage and damage >= need_damage[rank]) then
			local target = ladder[rank]
			if target then
				replace_turret(turret, target, true)
				return
			end
		end
	end
end

local function on_entity_died(event)
	local cause = event.cause
	if cause and cause.valid then
		local thresholds = promotions[cause.type]
		if thresholds then check_rank(cause, thresholds) end
	end
	-- A dying ranked turret: keep its priority targets for the base-turret ghost.
	local entity = event.entity
	if not entity.valid or not ranked[entity.name] then return end
	runtime_settings()
	if allow_ghost_rank then return end
	local s = state()
	-- A script may interrupt a death before the matching post event. Never
	-- retain the old list of prototypes beyond the next batch of deaths.
	if s.dying_tick ~= event.tick then
		if next(s.dying_targets) then s.dying_targets = {} end
		s.dying_tick = event.tick
	end
	local ignore
	if entity.type ~= 'artillery-turret' then ignore = entity.ignore_unprioritised_targets end
	s.dying_targets[entity.unit_number] = {
		targets=priority_targets(entity), ignore_unprioritised=ignore, control=control_settings(entity),
	}
end

-- A ranked turret's ghost becomes the base turret's ghost (unless ranked ghosts are allowed).
local function on_post_entity_died(event)
	local s = storage.heroturrets
	local saved = nil
	if s and s.dying_targets and event.unit_number then
		saved = s.dying_targets[event.unit_number]
		s.dying_targets[event.unit_number] = nil
	end
	runtime_settings()
	if allow_ghost_rank then return end
	local ghost = event.ghost
	if not (ghost and ghost.valid) then return end
	local info = ranked[ghost.ghost_name]
	if not info then return end

	local surface, position, force = ghost.surface, ghost.position, ghost.force
	local direction, quality = ghost.direction, ghost.quality
	local targets = saved and saved.targets or priority_targets(ghost)
	local ignore_unprioritised = saved and saved.ignore_unprioritised
	if ignore_unprioritised == nil then
		local ok, value = pcall(function() return ghost.ignore_unprioritised_targets end)
		if ok then ignore_unprioritised = value end
	end
	local wires, plan = wire_connections(ghost), ghost.insert_plan
	local original, old_unit = ghost.ghost_name, ghost.unit_number
	local params = {name='entity-ghost', inner_name=info.base, position=position, force=force,
		direction=direction, quality=quality, tags=ghost.tags}
	if not ghost.destroy() then return end
	local new_ghost = surface.create_entity(params)
	if not (new_ghost and new_ghost.valid) then
		params.inner_name = original
		new_ghost = surface.create_entity(params)
		if not (new_ghost and new_ghost.valid) then return end
	end
	if plan and next(plan) then new_ghost.insert_plan = plan end
	if saved and saved.control then restore_control(new_ghost, saved.control) end
	restore_targets(new_ghost, targets)
	if ignore_unprioritised ~= nil then pcall(function() new_ghost.ignore_unprioritised_targets = ignore_unprioritised end) end
	restore_wires(new_ghost, wires)
	local presets = remote.interfaces.paranoidal_turret_presets
	if old_unit and presets and presets.replace_ghost and new_ghost.valid then
		remote.call('paranoidal_turret_presets', 'replace_ghost', old_unit, new_ghost)
	end
end

-- A ranked turret that is built keeps at least the kills of its rank (Beta 8).
local function valid_count(n) return type(n) == 'number' and n >= 0 and n < math.huge end
local function turret_tags(stack, name)
	if not (stack and stack.valid and stack.valid_for_read and stack.type == 'item-with-tags'
		and stack.name:sub(-10) == '-with-tags') then return end
	local place = stack.prototype.place_result
	if not (place and place.name == name) then return end
	local tags = stack.tags
	if tags and valid_count(tags.kills) then return tags end
end

local function exact_tags(event, name)
	-- An entity's blueprint tags are not a mined turret. Player placement
	-- supplies consumed_items; robots and platforms supply the item stack.
	local items = event.consumed_items
	if items and items.valid then
		for i = 1, #items do
			local tags = turret_tags(items[i], name)
			if tags then return tags end
		end
	end
	return turret_tags(event.stack, name)
end

local function on_built(event)
	local entity = event.entity
	if not (entity and entity.valid) then return end
	if replacing[entity.unit_number] then return end
	local name = entity.name
	local info = ranked[name]
	if exact_counter and (info or ladders[name]) then
		local tags = exact_tags(event, name)
		if tags then
			entity.kills = math.min(MAX_COUNTER, math.floor(tags.kills))
			if damage_counter and valid_count(tags.damage_dealt) then entity.damage_dealt = tags.damage_dealt end
			return
		end
	end
	if not info or not kill_table[info.rank] then return end
	local multiplier = kill_multiplier[entity.type] or 1
	entity.kills = math.min(MAX_COUNTER, math.max(kill_table[info.rank] * multiplier, entity.kills or 0))
	-- The fuzzy fallback keeps the rank's kill floor only. No damage was
	-- carried by this build and rank-by-damage is an independent setting.
end

-- Exact counter: the mined turret's kills travel in the item tags.
local function on_mined(event)
	local entity, buffer = event.entity, event.buffer
	if not (entity and entity.valid and buffer and buffer.valid) then return end
	if not (ranked[entity.name] or ladders[entity.name]) then return end
	local kills, damage = entity.kills, damage_counter and entity.damage_dealt or 0
	if kills == 0 and damage == 0 then return end
	local products = entity.prototype.mineable_properties.products
	local drop = products and products[1] and products[1].name
	for i = 1, #buffer do
		local stack = buffer[i]
		if stack.valid_for_read and stack.name == drop and stack.quality == entity.quality
			and stack.type == 'item-with-tags' then
			stack.set_tag('kills', kills)
			stack.custom_description = {'heroturrets.kills', kills}
			if damage_counter then stack.set_tag('damage_dealt', damage) end
			return
		end
	end
end

-- Blueprints place base turrets instead of ranked ones (unless ranked blueprints are allowed).
local function blueprint_of(event)
	local stack = event.stack
	if stack and stack.valid_for_read and stack.is_blueprint then return stack end
	local record = event.record
	if record and record.valid and record.type == "blueprint" then return record end
	local player = game.get_player(event.player_index)
	if not player then return nil end
	for _, candidate in pairs({player.blueprint_to_setup, player.cursor_stack}) do
		if candidate and candidate.valid_for_read and candidate.is_blueprint then return candidate end
	end
	return nil
end

local function on_player_setup_blueprint(event)
	runtime_settings()
	if allow_blueprint_rank then return end
	local blueprint = blueprint_of(event)
	if not blueprint then return end
	local entities = blueprint.get_blueprint_entities()
	if not entities then return end
	local changed = false
	for _, entity in pairs(entities) do
		local info = ranked[entity.name]
		if info then
			entity.name = info.base
			changed = true
		end
	end
	if changed then blueprint.set_blueprint_entities(entities) end
end

---------------------------------------------------------------------------------------------------
-- Registration
---------------------------------------------------------------------------------------------------
-- Deaths that can raise a rank (enemies, worms, nests, turrets) or leave a ranked ghost (turrets).
local DIED_TYPES = {"unit", "unit-spawner", "turret", "character", "car", "spider-vehicle",
	"ammo-turret", "electric-turret", "fluid-turret", "artillery-turret"}

local function type_filters(types)
	local filters = {}
	for _, name in ipairs(types) do filters[#filters + 1] = {filter = "type", type = name} end
	return filters
end

function M.register()
	script.on_init(state)
	script.on_configuration_changed(function()
		local s = state()
		s.dying_turret_targets = nil -- 1.0.38 kept them forever when no ghost was created
		s.allow_pickup_rotations, s.initialized = nil, nil
	end)
	script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
		if string.find(event.setting, "heroturrets-", 1, true) == 1 then allow_ghost_rank = nil end
	end)

	if next(ladders) == nil then return end -- no ranked turrets were generated

	local turret_filters = type_filters(TURRET_TYPES)
	script.on_event(defines.events.on_entity_died, on_entity_died, type_filters(DIED_TYPES))
	script.on_event(defines.events.on_post_entity_died, on_post_entity_died, turret_filters)
	for _, id in ipairs({defines.events.on_built_entity, defines.events.on_robot_built_entity,
		defines.events.on_space_platform_built_entity, defines.events.script_raised_built, defines.events.script_raised_revive}) do
		script.on_event(id, on_built, turret_filters)
	end
	if exact_counter then
		script.on_event(defines.events.on_player_mined_entity, on_mined, turret_filters)
		script.on_event(defines.events.on_robot_mined_entity, on_mined, turret_filters)
		script.on_event(defines.events.on_space_platform_mined_entity, on_mined, turret_filters)
	end
	script.on_event(defines.events.on_player_setup_blueprint, on_player_setup_blueprint)
end

-- Interface for zzzparanoidal's demotion tool: a ranked turret becomes its base turret, kills and
-- damage start from zero (Beta 8). Returns the new turret or nil.
function M.demote(entity)
	if not (entity and entity.valid) then return nil end
	local info = ranked[entity.name]
	if not info then return nil end
	return replace_turret(entity, info.base, false)
end

-- Interface for zzzparanoidal's turret rotation: the same turret in another direction (all counters kept), for the
-- directions the engine does not let a script set in place. Returns the new turret or nil.
function M.turn(entity, direction)
	if not (entity and entity.valid and kill_multiplier[entity.type]) then return nil end
	return replace_turret(entity, entity.name, true, direction)
end

return M
