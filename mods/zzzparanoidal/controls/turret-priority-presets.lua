-- Shared targeting orders. The engine owns the actual lists; only an explicit publish
-- fans out changes. A blueprint carries an identity, never a second copy of the order.
local M = {}
local TAG = "pd_turret_priority"
local function state()
	local s = storage.turret_priority_presets
	if not s then
		s = {groups = {}, links = {}, serial = 0}
		storage.turret_priority_presets = s
	end
	return s
end

local function linked(unit)
	local s = storage.turret_priority_presets
	return s and s.links[unit]
end

function M.current(turret)
	local group = linked(turret.unit_number)
	if group and group.force == turret.force.index then return group end
end

function M.get(turret, id)
	local group = state().groups[id]
	if group and group.force == turret.force.index then return group end
end

function M.list(turret)
	local groups = {}
	for _, group in pairs(state().groups) do
		if group.force == turret.force.index then groups[#groups + 1] = group end
	end
	table.sort(groups, function(a, b) return a.name < b.name end)
	return groups
end

local function mark(member, group)
	if member.icon and member.icon.valid then member.icon.destroy() end
	local entity = member.entity
	member.icon = rendering.draw_sprite{sprite = "item/" .. group.item, surface = entity.surface,
		target = {type = "entity", entity = entity, offset = {0, 0.62}}, forces = {entity.force},
		x_scale = 0.55, y_scale = 0.55, only_in_alt_mode = true}
end

local function unlink(unit)
	local group = linked(unit)
	if not group then return end
	local member = group.members[unit]
	if member.icon and member.icon.valid then member.icon.destroy() end
	group.members[unit] = nil
	state().links[unit] = nil
end

-- Only visit members of the affected order, not the surface or other orders.
local function visit(group, action)
	for unit, member in pairs(group.members) do
		if member.entity.valid and member.entity.force.index == group.force then
			action(member, group)
		else
			unlink(unit)
		end
	end
end

local panel
local function capture(group, turret)
	group.targets = panel.read(turret)
	group.ignore = turret.ignore_unprioritised_targets
	group.air = panel.air(turret)
	group.version = group.version + 1
end

local function apply(member, group)
	local turret = member.entity
	panel.write(turret, group.targets)
	turret.ignore_unprioritised_targets = group.ignore
	panel.restore_air(turret, group.air)
end

function M.assign(turret, group, keep_list)
	local unit = turret.unit_number
	if linked(unit) ~= group then
		unlink(unit)
		if not group then return end
		local member = {entity = turret}
		group.members[unit], state().links[unit] = member, group
		script.register_on_object_destroyed(turret)
		mark(member, group)
	end
	if group and not keep_list then apply(group.members[unit], group) end
end

function M.create(turret, name, item)
	local s = state()
	s.serial = s.serial + 1
	-- Do not match foreign blueprints by display name, or recycle deleted IDs.
	local id = table.concat({game.default_map_gen_settings.seed or 0, game.tick, turret.unit_number, s.serial}, ":")
	local group = {id = id, name = name, item = item, force = turret.force.index, members = {}, version = 0}
	s.groups[id] = group
	capture(group, turret)
	M.assign(turret, group, true)
end

function M.rename(group, name, item)
	group.name, group.version = name, group.version + 1
	if group.item ~= item then
		group.item = item
		visit(group, mark)
	end
end

function M.publish(turret, group)
	capture(group, turret)
	visit(group, apply)
end

function M.delete(group)
	for unit in pairs(group.members) do unlink(unit) end
	state().groups[group.id] = nil
end

local function tag(ghost, id)
	local tags = ghost.tags or {}
	tags[TAG] = id
	ghost.tags = tags
end

local function source_group(entity)
	if panel.is_turret(entity) then return M.current(entity) end
	if entity and entity.valid and entity.type == "entity-ghost" then
		local tags = entity.tags
		if tags then return M.get(entity, tags[TAG]) end
	end
end

local function paste(event)
	local src, dst = event.source, event.destination
	if not (dst and dst.valid and src and src.valid) then return end
	local ghost = dst.type == "entity-ghost" and panel.types[dst.ghost_type]
	if not (ghost or panel.is_turret(dst)) then return end
	if not (panel.is_turret(src) or (src.type == "entity-ghost" and panel.types[src.ghost_type])) then return end
	local group = source_group(src)
	if group and group.force ~= dst.force.index then group = nil end
	if ghost then
		tag(dst, group and group.id)
	else
		M.assign(dst, group)
		if not group then panel.restore_air(dst, panel.air(src)) end
	end
end

local function blueprint(event)
	local bp = event.record or event.stack
	if not (bp and bp.valid and storage.turret_priority_presets) then return end
	for index, entity in pairs(event.mapping.get()) do
		local group = source_group(entity)
		if group then bp.set_blueprint_entity_tag(index, TAG, group.id) end
	end
end

-- Object destruction notifications are deferred until the end of the tick. HeroTurretRedux
-- may already have replaced the ranked ghost with a base ghost in the same post-death event.
local function died(event)
	local group = linked(event.unit_number)
	if not group then return end
	local ghost = event.ghost
	if not (ghost and ghost.valid) then
		local surface = game.surfaces[event.surface_index]
		ghost = surface and surface.find_entities_filtered{position = event.position, force = group.force,
			type = "entity-ghost", ghost_type = event.prototype.type, limit = 1}[1]
	end
	if ghost and ghost.valid then tag(ghost, group.id) end
end

-- Immediate mine/build pairs only. A later manual rebuild on the same tile is unrelated.
local replacing, pre_build
local function mined(event)
	local entity = event.entity
	if not (panel.is_turret(entity) and M.current(entity)) then return end
	local target = entity.get_upgrade_target()
	local pos = entity.position
	if not target and not (pre_build and pre_build.tick == event.tick and pre_build.player == event.player_index
		and math.abs(pre_build.x - pos.x) < 0.25 and math.abs(pre_build.y - pos.y) < 0.25) then return end
	replacing = {tick = event.tick, player = event.player_index, target = target and target.name,
		x = pos.x, y = pos.y, surface = entity.surface.index, id = M.current(entity).id}
end

local function built(event)
	local turret = event.entity
	if not (turret and turret.valid) then return end
	local overlay = event.name == defines.events.on_blueprint_settings_pasted
	local id = event.tags and event.tags[TAG]
	if overlay and turret.type == "entity-ghost" and panel.types[turret.ghost_type] then
		local group = M.get(turret, id)
		tag(turret, group and group.id)
		return
	end
	if not panel.is_turret(turret) then return end
	local r = replacing
	if not overlay and r and r.tick == event.tick and r.player == event.player_index and r.surface == turret.surface.index
		and (not r.target or r.target == turret.name) and r.x == turret.position.x and r.y == turret.position.y then
		id, replacing = id or r.id, nil
	end
	if id or overlay then
		local group = M.get(turret, id)
		M.assign(turret, group)
		if not group then panel.restore_air(turret, nil) end
	end
end

local function merge(event)
	local s = storage.turret_priority_presets
	if not s then return end
	local names = {}
	for _, group in pairs(s.groups) do
		if group.force == event.destination.index then names[group.name] = true end
	end
	for _, group in pairs(s.groups) do
		if group.force == event.source_index then
			local base, suffix = group.name, 1
			while names[group.name] do
				suffix = suffix + 1
				group.name = base .. " " .. suffix
			end
			names[group.name] = true
			group.force = event.destination.index
			visit(group, mark)
		end
	end
end

function M.sync()
	local s = storage.turret_priority_presets
	if not s then return end
	for _, group in pairs(s.groups) do
		local targets = {}
		for _, name in ipairs(group.targets) do
			if prototypes.entity[name] then targets[#targets + 1] = name end
		end
		group.targets = targets
		if not prototypes.item[group.item] then group.item = "gun-turret" end
		visit(group, function(member, current)
			if not (member.icon and member.icon.valid) or member.icon.sprite ~= "item/" .. current.item then
				mark(member, current)
			end
		end)
	end
end

function M.install(on, api)
	panel = api
	on(defines.events.on_entity_settings_pasted, paste)
	on(defines.events.on_entity_cloned, paste)
	on(defines.events.on_player_setup_blueprint, blueprint)
	on(defines.events.on_post_entity_died, died)
	on(defines.events.on_forces_merged, merge)
	on(defines.events.on_object_destroyed, function(e)
		if e.type == defines.target_type.entity then unlink(e.useful_id) end
	end)
	on(defines.events.on_pre_build, function(e)
		pre_build = {tick = e.tick, player = e.player_index, x = e.position.x, y = e.position.y}
	end)
	for _, event in ipairs({defines.events.on_player_mined_entity, defines.events.on_robot_mined_entity,
		defines.events.on_space_platform_mined_entity}) do on(event, mined) end
	for _, event in ipairs({defines.events.on_built_entity, defines.events.on_robot_built_entity,
		defines.events.on_space_platform_built_entity, defines.events.script_raised_revive,
		defines.events.on_blueprint_settings_pasted}) do on(event, built) end
end

return M
