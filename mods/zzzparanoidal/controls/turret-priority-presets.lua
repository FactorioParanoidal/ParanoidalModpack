-- Shared targeting orders. The engine owns the actual lists; only an explicit publish
-- fans out changes. A blueprint carries an identity, never a second copy of the order.
local M = {}
local TAG = "pd_turret_priority"
local GHOST = "pd_turret_priority_ghost"
local REVISION = "pd_turret_priority_revision"
local AIR = "pd_turret_priority_air"
local function state()
	local s = storage.turret_priority_presets
	if not s then
		s = {groups = {}, links = {}, serial = 0, ghosts_indexed = true}
		storage.turret_priority_presets = s
	end
	return s
end

local function linked(unit)
	local s = storage.turret_priority_presets
	return s and s.links[unit]
end

-- A synchronous replacement may only have the old unit number, not a live entity.
function M.for_unit(unit, force_index)
	local group = linked(unit)
	if group and group.force == force_index then return group end
end

function M.current(turret)
	return M.for_unit(turret.unit_number, turret.force.index)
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
	-- The native filter strip is drawn by the engine along the bottom edge.
	local y = math.min(-0.45, entity.selection_box.left_top.y - entity.position.y + 0.32)
	member.icon = rendering.draw_sprite{sprite = "item/" .. group.item, surface = entity.surface,
		target = {type = "entity", entity = entity, offset = {0, y}}, forces = {entity.force},
		x_scale = 0.55, y_scale = 0.55, only_in_alt_mode = true}
end

-- A ghost is both a member and the carrier of the link for its future real turret.
local function tag(ghost, group)
	local tags = ghost.tags or {}
	tags[TAG] = group and group.id
	tags[GHOST] = group and ghost.unit_number
	tags[REVISION] = group and group.version
	tags[AIR] = nil -- The live ghost now owns its undo record.
	ghost.tags = tags
end

local function unlink(unit)
	local group = linked(unit)
	if not group then return end
	local member = group.members[unit]
	if member.entity.valid and member.entity.type == "entity-ghost" then tag(member.entity, nil) end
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
	if turret.type == "entity-ghost" then tag(turret, group) end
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

function M.track_ghost(entity)
	if entity.type ~= "entity-ghost" or M.current(entity) then return end
	local tags = entity.tags
	local group = tags and M.get(entity, tags[TAG])
	if group then M.assign(entity, group, true) end
end

-- Before ghosts joined the member index, their only persistent link was in tags.
-- Recover those links and move old icons once, including saves without a version bump.
function M.restore_legacy_ghosts()
	local s = storage.turret_priority_presets
	if not s or s.ghosts_indexed then return end
	if next(s.groups) then
		local types = {}
		for kind in pairs(panel.types) do types[#types + 1] = kind end
		for _, group in pairs(s.groups) do visit(group, mark) end
		for _, surface in pairs(game.surfaces) do
			for _, ghost in pairs(surface.find_entities_filtered{type = "entity-ghost", ghost_type = types}) do
				M.track_ghost(ghost)
			end
		end
	end
	s.ghosts_indexed = true
end

local function source_group(entity)
	if not panel.is_turret(entity) then return end
	M.track_ghost(entity)
	return M.current(entity)
end

local function paste(event)
	local src, dst = event.source, event.destination
	if not (panel.is_turret(dst) and panel.is_turret(src)) or src.unit_number == dst.unit_number then return end
	local group = source_group(src)
	if group and group.force ~= dst.force.index then group = nil end
	-- The engine has copied the actual order, which may include unpublished edits.
	M.assign(dst, group, true)
	panel.restore_air(dst, panel.air(src))
end

local function blueprint_stack(stack)
	if stack and stack.valid and stack.valid_for_read and stack.is_blueprint and stack.is_blueprint_setup() then
		return stack
	end
end

local function blueprint(event)
	local s = storage.turret_priority_presets
	if not (s and next(s.groups)) then return end
	local bp = event.record
	if not (bp and bp.valid and bp.type == "blueprint" and bp.is_blueprint_setup()) then
		-- Ctrl+C/X may expose only the temporary blueprint in the player's cursor.
		local player = game.get_player(event.player_index)
		bp = blueprint_stack(event.stack) or (player and (blueprint_stack(player.blueprint_to_setup)
			or blueprint_stack(player.cursor_stack)))
	end
	if not bp then return end
	for index, entity in pairs(event.mapping.get()) do
		local group = source_group(entity)
		if group then
			bp.set_blueprint_entity_tag(index, TAG, group.id)
			bp.set_blueprint_entity_tag(index, REVISION, group.version)
			-- The native list is local to this member, not necessarily the published one.
			bp.set_blueprint_entity_tag(index, AIR, panel.air(entity) or false)
		end
	end
end

-- Blueprint tags can come from older or edited blueprints. Do not mix the
-- publisher's undo with another member's list or feed arbitrary fields to undo.
local function blueprint_air(value)
	if type(value) ~= "table" or type(value.ignore) ~= "boolean" then return end
	local function names(list)
		if type(list) ~= "table" then return false end
		for _, name in ipairs(list) do if type(name) ~= "string" then return false end end
		return true
	end
	if names(value.kept) and names(value.removed) and (value.original == nil or names(value.original)) then
		return value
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
	if panel.is_turret(ghost) and ghost.force.index == group.force then
		M.assign(ghost, group, true)
		panel.restore_air(ghost, panel.air_for_unit(event.unit_number))
	end
end

-- Hero can replace the ranked ghost after our post-death handler. Only the
-- exact retired member can pass its link and independent undo to its successor.
local function replace_ghost(old, ghost)
	local group = linked(old)
	local member = group and group.members[old]
	if not member or member.entity.valid or not panel.is_turret(ghost) or ghost.type ~= "entity-ghost"
		or ghost.force.index ~= group.force or M.current(ghost) then return end
	local tags = ghost.tags
	if not tags or tags[TAG] ~= group.id or tags[GHOST] ~= old then return end
	M.assign(ghost, group, true)
	panel.restore_air(ghost, panel.air_for_unit(old))
	unlink(old)
end

-- Immediate mine/build pairs only. A later manual rebuild on the same tile is unrelated.
local replacing, pre_build
local function mined(event)
	local entity = event.entity
	if not panel.is_turret(entity) or entity.type == "entity-ghost" then return end
	local group = M.current(entity)
	local actor = event.player_index or event.robot or event.platform
	if not actor or not group and not panel.air_for_unit(entity.unit_number) then return end
	local target, quality = entity.get_upgrade_target()
	local pos = entity.position
	if not target and not (event.player_index and pre_build and pre_build.tick == event.tick and pre_build.player == event.player_index
		and math.abs(pre_build.x - pos.x) < 0.25 and math.abs(pre_build.y - pos.y) < 0.25) then return end
	replacing = {tick = event.tick, actor = actor, target = target and target.name, quality = quality and quality.name,
		x = pos.x, y = pos.y, surface = entity.surface.index, force = entity.force.index, id = group and group.id,
		version = group and group.version, targets = panel.read(entity), ignore = entity.ignore_unprioritised_targets,
		air = panel.air(entity)}
end

local function built(event)
	local turret = event.entity
	if not panel.is_turret(turret) then return end
	local overlay = event.name == defines.events.on_blueprint_settings_pasted
	local ghost = turret.type == "entity-ghost"
	local tags = event.tags or {}
	if ghost and not overlay and not tags[TAG] then tags = turret.tags or tags end
	local id = tags[TAG]
	local r = replacing
	if not overlay and not ghost and r and r.tick == event.tick and r.actor == (event.player_index or event.robot or event.platform)
		and r.surface == turret.surface.index and r.force == turret.force.index and (not r.target or r.target == turret.name)
		and (not r.quality or r.quality == turret.quality.name) and r.x == turret.position.x and r.y == turret.position.y then
		replacing = nil
		if not id then
			local current = r.id and M.get(turret, r.id)
			local keep = not current or current.version == r.version
			M.assign(turret, current, keep)
			if keep then
				panel.write(turret, r.targets)
				turret.ignore_unprioritised_targets = r.ignore
				panel.restore_air(turret, r.air)
			end
			return
		end
	end
	if not (id or overlay) then return end
	local group = M.get(turret, id)
	-- Revival keeps the ghost's actual order and independent anti-flyer undo state.
	-- Fresh copies keep their local edits; old blueprints follow later publications.
	local previous = group and not ghost and not overlay and group.members[tags[GHOST]]
	local revived = previous and not previous.entity.valid
	local keep = group and (revived or tags[REVISION] == group.version)
	M.assign(turret, group, keep)
	if revived then
		panel.restore_air(turret, panel.air_for_unit(tags[GHOST]))
		unlink(tags[GHOST])
	elseif keep then
		panel.restore_air(turret, blueprint_air(tags[AIR]))
	elseif not group then
		panel.restore_air(turret, nil)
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
	remote.add_interface("paranoidal_turret_presets", {replace_ghost = replace_ghost})
	on(defines.events.on_entity_settings_pasted, paste)
	on(defines.events.on_entity_cloned, paste)
	on(defines.events.on_player_setup_blueprint, blueprint)
	on(defines.events.on_post_entity_died, died)
	on(defines.events.script_raised_built, function(e)
		if e.entity.valid and e.entity.type == "entity-ghost" then built(e) end
	end)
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
