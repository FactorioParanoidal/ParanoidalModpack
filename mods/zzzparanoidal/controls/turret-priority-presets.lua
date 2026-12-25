-- Shared targeting orders. The engine owns each turret's actual list; only
-- explicit publication updates linked turrets. Blueprints carry a portable
-- published snapshot in addition to the local group identity.
local M = {}
local on_blueprint = require("controls.blueprint-tags")
local TAG = "pd_turret_priority"
local GHOST = "pd_turret_priority_ghost"
local REVISION = "pd_turret_priority_revision"
local AIR = "pd_turret_priority_air"
local SNAPSHOT = "pd_turret_priority_snapshot"
local panel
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

-- Pickers, imports and force merges must agree on uniqueness and the editor's
-- character limit. Factorio's string.lower handles only ASCII.
function M.fold(s)
	return (s:lower():gsub("\208[\128-\191]", function(c)
		local b = c:byte(2)
		if b == 129 then return "ё" end
		if b >= 144 and b < 160 then return string.char(208, b + 32) end
		if b >= 160 and b < 176 then return string.char(209, b - 32) end
		return c
	end))
end

local MAX_NAME = 40
function M.valid_name(name)
	if type(name) ~= "string" or #name > 4 * MAX_NAME or not name:find("%S") or name:find("[%[%]%c]") then return false end
	local _, length = name:gsub("[^\128-\191]", "")
	return length > 0 and length <= MAX_NAME
end

local function unique_name(base, occupied)
	local name, suffix = base, 1
	while occupied[M.fold(name)] do
		suffix = suffix + 1
		local tail = " " .. suffix
		local count, last = 0, #base
		for start in base:gmatch("()[^\128-\191]") do
			count = count + 1
			if count > MAX_NAME - #tail then last = start - 1 break end
		end
		name = base:sub(1, last) .. tail
	end
	return name
end

function M.name_taken(turret, name, except)
	local force, key = turret.force.index, M.fold(name)
	for _, group in pairs(state().groups) do
		if group.force == force and group ~= except and M.fold(group.name) == key then return true end
	end
	return false
end

function M.list(turret, query)
	local groups, force = {}, turret.force.index
	local search = query and query ~= "" and M.fold(query)
	for _, group in pairs(state().groups) do
		if group.force == force and (not search or M.fold(group.name):find(search, 1, true)) then
			groups[#groups + 1] = group
		end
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

-- Renames and icon changes refresh the GUI but do not supersede turret settings.
local function revision(group)
	return group.target_revision or group.version
end

-- A ghost is both a member and the carrier of the link for its future real turret.
local function tag(ghost, group)
	local tags = ghost.tags or {}
	-- An unlinked ghost has no group member to recover its undo from on revival.
	local undo = not group and panel.air_for_unit(ghost.unit_number) or nil
	if not (group or undo or tags[TAG] or tags[GHOST] or tags[REVISION] or tags[AIR] ~= nil or tags[SNAPSHOT]) then return end
	tags[TAG] = group and group.id
	tags[GHOST] = group and ghost.unit_number
	tags[REVISION] = group and revision(group)
	tags[AIR] = undo
	tags[SNAPSHOT] = nil -- Already resolved, or deliberately unlinked.
	ghost.tags = tags
end

function M.refresh_undo_tag(turret)
	if turret.type == "entity-ghost" and not M.current(turret) then tag(turret, nil) end
end

local function unlink(unit, reassigning)
	local group = linked(unit)
	if not group then return end
	local member = group.members[unit]
	if not reassigning and member.entity.valid and member.entity.type == "entity-ghost" then tag(member.entity, nil) end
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

local function capture(group, turret)
	group.targets = panel.read(turret)
	group.ignore = turret.ignore_unprioritised_targets
	group.air = panel.air(turret)
	group.version = group.version + 1
	group.target_revision = group.version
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
		unlink(unit, true)
		if group then
			local member = {entity = turret}
			group.members[unit], state().links[unit] = member, group
			script.register_on_object_destroyed(turret)
			mark(member, group)
		end
	end
	if turret.type == "entity-ghost" then tag(turret, group) end
	if group and not keep_list then apply(group.members[unit], group) end
end

local function new_group(turret, name, item)
	local s = state()
	s.serial = s.serial + 1
	local id = table.concat({game.default_map_gen_settings.seed or 0, game.tick, turret.unit_number, s.serial}, ":")
	local group = {id = id, name = name, item = item, force = turret.force.index, members = {}, version = 0}
	s.groups[id] = group
	return group
end

function M.create(turret, name, item)
	local group = new_group(turret, name, item)
	capture(group, turret)
	M.assign(turret, group, true)
end

function M.rename(group, name, item)
	group.target_revision = revision(group)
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
	M.track_ghost(entity)
	return M.current(entity)
end

-- Only dense, duplicate-free arrays can be replayed as priority slots. Filter
-- removed prototypes in the same pass instead of making two complete copies.
local function name_list(value)
	if type(value) ~= "table" or table_size(value) ~= #value then return end
	local list, seen = {}, {}
	for i = 1, #value do
		local name = value[i]
		if type(name) ~= "string" or seen[name] then return end
		seen[name] = true
		if prototypes.entity[name] then list[#list + 1] = name end
	end
	return list
end

-- Blueprint tags can come from older or edited blueprints. Do not mix the
-- publisher's undo with another member's list or feed arbitrary fields to undo.
local function blueprint_air(value)
	if type(value) ~= "table" or type(value.ignore) ~= "boolean" then return end
	local kept, removed, original = name_list(value.kept), name_list(value.removed), name_list(value.original)
	if kept and removed and (value.original == nil or original) then
		return {ignore = value.ignore, kept = kept, removed = removed, original = original}
	end
end

function M.track_ghost(entity)
	if entity.type ~= "entity-ghost" or M.current(entity) then return end
	local tags = entity.tags
	local group = tags and M.get(entity, tags[TAG])
	if group then
		M.assign(entity, group, true)
	elseif tags and tags[AIR] and not panel.air_for_unit(entity.unit_number) then
		-- A script can recreate an unlinked ghost with its tags but without
		-- a build event (e.g. replacing a ranked ghost with the base turret).
		local undo = blueprint_air(tags[AIR])
		if undo then panel.restore_air(entity, undo) end
	end
end

local function same_list(a, b)
	if not a or not b then return a == b end
	if #a ~= #b then return false end
	for i, name in ipairs(a) do if b[i] ~= name then return false end end
	return true
end

local function same_air(a, b)
	if not a or not b then return a == b end
	return a.ignore == b.ignore and same_list(a.kept, b.kept) and same_list(a.removed, b.removed)
		and same_list(a.original, b.original)
end

local function snapshot(group)
	return {name = group.name, item = group.item, targets = group.targets, ignore = group.ignore, air = group.air}
end

-- An isolated sandbox has its own force. Never attach a destination to a
-- foreign group, or change an existing local preset on behalf of a paste.
local function import(turret, value)
	if type(value) ~= "table" or not M.valid_name(value.name)
		or type(value.item) ~= "string" or type(value.ignore) ~= "boolean" then return end
	local targets = name_list(value.targets)
	if not targets then return end
	local air = blueprint_air(value.air)
	if value.air ~= nil and not air then return end
	local force, key = turret.force.index, M.fold(value.name)
	local item = prototypes.item[value.item] and value.item or "gun-turret"
	local occupied, copy = {}
	for _, group in pairs(state().groups) do
		if group.force == force then
			local existing = M.fold(group.name)
			occupied[existing] = true
			if (existing == key or group.import_name and M.fold(group.import_name) == key) and group.item == item
				and group.ignore == value.ignore and same_list(group.targets, targets) and same_air(group.air, air) then
				if existing == key then return group end
				if not copy or group.name < copy.name then copy = group end
			end
		end
	end
	if copy then return copy end
	local group = new_group(turret, unique_name(value.name, occupied), item)
	group.import_name = value.name
	group.targets, group.ignore, group.air = targets, value.ignore, air
	return group
end

local function paste(event)
	local src, dst = event.source, event.destination
	if not (panel.is_turret(dst) and panel.is_turret(src)) or src.unit_number == dst.unit_number then return end
	local group = source_group(src)
	if group and group.force ~= dst.force.index then group = import(dst, snapshot(group)) end
	-- The engine has copied the actual order, which may include unpublished edits.
	M.assign(dst, group, true)
	panel.restore_air(dst, panel.air_for_unit(src.unit_number))
end

local function blueprint(bp, index, entity)
	if not panel.is_turret(entity) then return end
	local group = source_group(entity)
	local undo = panel.air_for_unit(entity.unit_number)
	local tags = entity.type == "entity-ghost" and entity.tags
	if group then
		bp.set_blueprint_entity_tag(index, TAG, group.id)
		bp.set_blueprint_entity_tag(index, REVISION, revision(group))
		bp.set_blueprint_entity_tag(index, SNAPSHOT, snapshot(group))
	elseif tags and (tags[TAG] or tags[REVISION] or tags[SNAPSHOT]) then
		bp.set_blueprint_entity_tag(index, TAG, nil)
		bp.set_blueprint_entity_tag(index, REVISION, nil)
		bp.set_blueprint_entity_tag(index, SNAPSHOT, nil)
	end
	-- Never transfer a live ghost's identity or the publisher's undo record.
	if tags and tags[GHOST] then bp.set_blueprint_entity_tag(index, GHOST, nil) end
	if undo or group or tags and tags[AIR] ~= nil then bp.set_blueprint_entity_tag(index, AIR, undo or false) end
end

-- Object destruction notifications are deferred until the end of the tick. HeroTurretRedux
-- may already have replaced the ranked ghost with a base ghost in the same post-death event.
local function died(event)
	local group = linked(event.unit_number)
	local undo = panel.air_for_unit(event.unit_number)
	if not (group or undo) then return end
	local ghost = event.ghost
	if not (ghost and ghost.valid) then
		if not group then return end -- No safe fallback owner for an unlinked turret.
		local surface = game.surfaces[event.surface_index]
		ghost = surface and surface.find_entities_filtered{position = event.position, force = group.force,
			type = "entity-ghost", ghost_type = event.prototype.type, limit = 1}[1]
	end
	if panel.is_turret(ghost) and (not group or ghost.force.index == group.force) then
		if group then M.assign(ghost, group, true) end
		panel.restore_air(ghost, undo)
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
	if not actor or (not group and not panel.air_for_unit(entity.unit_number)) then return end
	local target, quality = entity.get_upgrade_target()
	local pos = entity.position
	if not target and not (event.player_index and pre_build and pre_build.tick == event.tick and pre_build.player == event.player_index
		and math.abs(pre_build.x - pos.x) < 0.25 and math.abs(pre_build.y - pos.y) < 0.25) then return end
	replacing = {tick = event.tick, actor = actor, target = target and target.name, quality = quality and quality.name,
		x = pos.x, y = pos.y, surface = entity.surface.index, force = entity.force.index, id = group and group.id,
		version = group and revision(group), targets = panel.read(entity), ignore = entity.ignore_unprioritised_targets,
		air = panel.air(entity)}
end

local function built(event)
	local turret = event.entity
	if not panel.is_turret(turret) then return end
	local overlay = event.name == defines.events.on_blueprint_settings_pasted
	local ghost = turret.type == "entity-ghost"
	local tags = event.tags or {}
	if ghost and not overlay and not tags[TAG] and tags[AIR] == nil then tags = turret.tags or tags end
	local id = tags[TAG]
	local r = replacing
	if not overlay and not ghost and r and r.tick == event.tick and r.actor == (event.player_index or event.robot or event.platform)
		and r.surface == turret.surface.index and r.force == turret.force.index and (not r.target or r.target == turret.name)
		and (not r.quality or r.quality == turret.quality.name) and r.x == turret.position.x and r.y == turret.position.y then
		replacing = nil
		if not id and tags[AIR] == nil then
			local current = r.id and M.get(turret, r.id)
			local keep = not current or revision(current) == r.version
			M.assign(turret, current, keep)
			if keep then
				panel.write(turret, r.targets)
				turret.ignore_unprioritised_targets = r.ignore
				panel.restore_air(turret, r.air)
			end
			return
		end
	end
	if not (id or overlay or tags[AIR]) then return end
	local group = type(id) == "string" and M.get(turret, id) or nil
	local imported = not group and type(id) == "string" and tags[SNAPSHOT] ~= nil
	if imported then group = import(turret, tags[SNAPSHOT]) end
	-- Revival and portable imports preserve the native settings; on the same
	-- force an old blueprint still follows explicit publications of its preset.
	local previous = group and not imported and not ghost and not overlay and group.members[tags[GHOST]]
	local revived = previous and not previous.entity.valid
	local keep = group and (imported or revived or tags[REVISION] == revision(group))
	M.assign(turret, group, keep)
	if revived then
		panel.restore_air(turret, panel.air_for_unit(tags[GHOST]))
		unlink(tags[GHOST])
	elseif keep or not id then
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
		if group.force == event.destination.index then names[M.fold(group.name)] = true end
	end
	for _, group in pairs(s.groups) do
		if group.force == event.source_index then
			group.name = unique_name(group.name, names)
			names[M.fold(group.name)] = true
			group.force = event.destination.index
			visit(group, mark)
		end
	end
end

function M.sync()
	local s = storage.turret_priority_presets
	if not s then return end
	for _, group in pairs(s.groups) do
		local targets = name_list(group.targets)
		if targets then group.targets = targets end
		if group.air then group.air = blueprint_air(group.air) end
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
	local entities = require("controls.entity-events")
	local with_ghosts = entities.types(panel.types, true)
	on(defines.events.on_entity_settings_pasted, paste)
	entities.on(defines.events.on_entity_cloned, paste, with_ghosts)
	on_blueprint(on, blueprint)
	on(defines.events.on_post_entity_died, died)
	entities.on(defines.events.script_raised_built, function(e)
		if e.entity.valid and e.entity.type == "entity-ghost" then built(e) end
	end, with_ghosts)
	on(defines.events.on_forces_merged, merge)
	on(defines.events.on_object_destroyed, function(e)
		if e.type == defines.target_type.entity then unlink(e.useful_id) end
	end)
	on(defines.events.on_pre_build, function(e)
		local s, presets = storage.turret_priority_groups, storage.turret_priority_presets
		if not (s and next(s.air) or presets and next(presets.links)) then return end
		pre_build = {tick = e.tick, player = e.player_index, x = e.position.x, y = e.position.y}
	end)
	local mine_filters = entities.types(panel.types)
	for _, event in ipairs({defines.events.on_player_mined_entity, defines.events.on_robot_mined_entity,
		defines.events.on_space_platform_mined_entity}) do entities.on(event, mined, mine_filters) end
	for _, event in ipairs({defines.events.on_built_entity, defines.events.on_robot_built_entity,
		defines.events.on_space_platform_built_entity, defines.events.script_raised_revive}) do
		entities.on(event, built, with_ghosts)
	end
	on(defines.events.on_blueprint_settings_pasted, built)
end

return M
