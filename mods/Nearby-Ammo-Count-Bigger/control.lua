--[[
Nearby Ammo Count (Paranoidal fork).

Every turret near a connected player gets at most one persistent render object.
Objects are updated in place only when the shown value, colour or set of viewers
changes; turrets nobody should see have no object at all.

Work is spread over ticks: each tick refreshes a slice of the tracked turrets so
that every turret is refreshed once per update period. The turret search around
a player runs only when the player moved, changed surface, forces changed, or
after RESCAN_MAX_AGE ticks; turrets built nearby are added through build events.

Tracking state and the fractional work budget live in `storage`. Module locals
hold derived settings/prototypes and the handler registration restored on load.
]]

local RADIUS = 100
local RADIUS_SQ = RADIUS * RADIUS
local RESCAN_CHECK_TICKS = 30
local RESCAN_MAX_AGE = 300
local RESCAN_MOVE_SQ = 16 * 16

local SETTING_PREFIX = "nearby-ammo-"
local SETTING_ONLY_DEFICIT = "nearby-ammo-only-deficit"
local SETTING_DEFICIT_PERCENT = "nearby-ammo-deficit-percent"

local TURRET_INV = defines.inventory.turret_ammo
local ICON_SPRITE = "ammo-icon-white"
local ICON_LAYER = "entity-info-icon-above"
local TEXT_SCALE = 2.5

local LEVEL_CRITICAL, LEVEL_LOW, LEVEL_NORMAL = 1, 2, 3

-- Derived from runtime-global settings (see read_settings).
local disp_mode = "magazine"
local text_mode = true
local period = 15
local level_color = {}
local level_hidden = {}
local colorbase_r, colorbase_g, colorbase_b, colorbase_a
local norm_r, norm_g, norm_b, norm_a
local crit_r, crit_g, crit_b, crit_a

-- Derived from prototypes.
local limit_cache, mag_size_cache = {}, {}
local on_tick, tick_active

local function set_tick_active(active)
	if tick_active ~= active then
		tick_active = active
		script.on_event(defines.events.on_tick, active and on_tick or nil)
	end
end

local function turret_limit(name)
	local x = limit_cache[name]
	if x == nil then
		x = prototypes.entity[name].automated_ammo_count or 0
		if x < 1 then x = 1 end
		limit_cache[name] = x
	end
	return x
end

local function mag_size(name)
	local x = mag_size_cache[name]
	if x == nil then
		x = prototypes.item[name].magazine_size or 1
		mag_size_cache[name] = x
	end
	return x
end

local function read_settings()
	local g = settings.global
	disp_mode = g["nearby-ammo-display-mode"].value
	text_mode = disp_mode == "shot" or disp_mode == "magazine"

	local ups = g["nearby-ammo-update-per-second"].value
	period = math.max(1, math.floor(60 / ups))

	local norm = g["nearby-ammo-color-normal"].value
	local low = g["nearby-ammo-color-low"].value
	local crit = g["nearby-ammo-color-critical"].value
	level_color[LEVEL_CRITICAL], level_color[LEVEL_LOW], level_color[LEVEL_NORMAL] = crit, low, norm
	for level, color in pairs(level_color) do
		level_hidden[level] = (color.a or 1) <= 0
	end

	colorbase_r, colorbase_g, colorbase_b, colorbase_a = low.r, low.g, low.b, low.a
	norm_r, norm_g, norm_b, norm_a = norm.r - low.r, norm.g - low.g, norm.b - low.b, norm.a - low.a
	crit_r, crit_g, crit_b, crit_a = crit.r - low.r, crit.g - low.g, crit.b - low.b, crit.a - low.a
end

-- Per-user filter: false = show every tracked turret, number = fraction of the
-- inserter fill limit (automated_ammo_count) below which the counter is shown.
local function player_factor(player)
	local s = player.mod_settings
	if not s[SETTING_ONLY_DEFICIT].value then return false end
	return s[SETTING_DEFICIT_PERCENT].value / 100
end

---------------------------------------------------------------------------
-- State

local function reset_state()
	rendering.clear(script.mod_name)
	storage.turrets = {} -- [unit_number] = record
	storage.list = {}    -- array of unit_number, round-robin order
	storage.pos = {}     -- [unit_number] = index in list
	storage.cursor = 1
	storage.players = {} -- [player_index] = scan state
	storage.budget = 0
	set_tick_active(false)
end

local function ensure_state()
	if not storage.list then reset_state() end
end

local function destroy_objects()
	rendering.clear(script.mod_name)
	for _, rec in pairs(storage.turrets) do
		rec.obj, rec.value, rec.level = nil, nil, nil
		rec.viewers = {}
		rec.seen_m = nil
	end
end

local function add_watch(unit, entity, player_index)
	local turrets = storage.turrets
	local rec = turrets[unit]
	if not rec then
		rec = {
			entity = entity,
			surface = entity.surface_index,
			force = entity.force_index,
			limit = turret_limit(entity.name),
			watchers = {},
			nwatch = 0,
			viewers = {},
		}
		turrets[unit] = rec
		local list = storage.list
		list[#list + 1] = unit
		storage.pos[unit] = #list
		if #list == 1 then
			storage.budget = period - 1 -- first result on the next tick, without over-polling
			set_tick_active(true)
		end
	end
	if not rec.watchers[player_index] then
		rec.watchers[player_index] = true
		rec.nwatch = rec.nwatch + 1
		rec.seen_m = nil
	end
end

local function remove_record(unit)
	local rec = storage.turrets[unit]
	if not rec then return end
	if rec.obj then rec.obj.destroy() end
	storage.turrets[unit] = nil
	for pi in pairs(rec.watchers) do
		local ps = storage.players[pi]
		if ps then ps.set[unit] = nil end
	end

	local list, pos = storage.list, storage.pos
	local i, last = pos[unit], #list
	local moved = list[last]
	list[i] = moved
	pos[moved] = i
	list[last] = nil
	pos[unit] = nil
	if last == 1 then
		storage.cursor, storage.budget = 1, 0
		set_tick_active(false)
	end
end

local function remove_watch(unit, player_index)
	local rec = storage.turrets[unit]
	if not (rec and rec.watchers[player_index]) then return end
	rec.watchers[player_index] = nil
	rec.nwatch = rec.nwatch - 1
	rec.seen_m = nil
	if rec.nwatch <= 0 then remove_record(unit); return end
	-- Visibility is access-sensitive. Don't leave a departed viewer on a
	-- shared object until its next round-robin update. Empty means everyone
	-- to the renderer, so remove the object instead of assigning {}.
	local viewers = rec.viewers
	for i = 1, #viewers do
		if viewers[i] == player_index then
			table.remove(viewers, i)
			if rec.obj and rec.obj.valid then
				if #viewers > 0 then rec.obj.players = viewers
				else rec.obj.destroy(); rec.obj = nil end
			end
			break
		end
	end
end

local function drop_player(player_index)
	local ps = storage.players[player_index]
	if not ps then return end
	for unit in pairs(ps.set) do
		remove_watch(unit, player_index)
	end
	storage.players[player_index] = nil
end

-- Forces whose turrets this player may see: own force and forces that
-- consider the player's force a friend (same rule as the original mod).
local function visible_forces(player_force, own)
	local result = {player_force}
	for _, f in pairs(game.forces) do
		if f.index ~= own and f.get_friend(player_force) then
			result[#result + 1] = f
		end
	end
	return result
end

local function scan_player(ps, surface, position, forces)
	local found = surface.find_entities_filtered{
		type = "ammo-turret",
		position = position,
		radius = RADIUS,
		force = forces,
	}
	local pi = ps.index
	local old, new = ps.set, {}
	for i = 1, #found do
		local t = found[i]
		local unit = t.unit_number
		new[unit] = true
		if not old[unit] then add_watch(unit, t, pi) end
	end
	for unit in pairs(old) do
		if not new[unit] then remove_watch(unit, pi) end
	end
	ps.set = new
end

local function check_players(tick)
	local states = storage.players
	local forces_by_index -- only allocated for passes that scan, never kept across events
	for pi in pairs(states) do
		local p = game.get_player(pi)
		if not (p and p.connected) then drop_player(pi) end
	end
	for _, p in pairs(game.connected_players) do
		local pi = p.index
		local ps = states[pi]
		if not ps then
			ps = {index = pi, factor = player_factor(p), set = {}}
			states[pi] = ps
		end
		local surface_index, pos = p.surface_index, p.position
		local rescan = not ps.tick or ps.surface ~= surface_index or tick - ps.tick >= RESCAN_MAX_AGE
		if not rescan then
			local dx, dy = pos.x - ps.x, pos.y - ps.y
			rescan = dx * dx + dy * dy >= RESCAN_MOVE_SQ
		end
		if rescan then
			local force = p.force
			local index = force.index
			forces_by_index = forces_by_index or {}
			local forces = forces_by_index[index]
			if not forces then
				forces = visible_forces(force, index)
				forces_by_index[index] = forces
			end
			scan_player(ps, p.surface, pos, forces)
			ps.surface = surface_index
			ps.x, ps.y = pos.x, pos.y
			ps.tick = tick
		end
	end
end

local function mark_all_for_rescan()
	for _, ps in pairs(storage.players) do ps.tick = nil end
end

---------------------------------------------------------------------------
-- Per-turret refresh

local function hide(rec)
	if rec.obj then
		rec.obj.destroy()
		rec.obj = nil
	end
	-- Text and icon creation always set value, even for an empty turret.
	if rec.value ~= nil then rec.value, rec.level = nil, nil end
	-- Keep the cached viewer decision, even when it is empty.
end

local function update_viewers(rec, m)
	if rec.seen_m == m then return false end
	local viewers = rec.viewers
	local nv, changed = 0, false
	for pi in pairs(rec.watchers) do
		local ps = storage.players[pi]
		if ps then
			local f = ps.factor
			if m == 0 or not f or m < rec.limit * f then
				nv = nv + 1
				if viewers[nv] ~= pi then
					viewers[nv], changed = pi, true
				end
			end
		end
	end
	for i = #viewers, nv + 1, -1 do
		viewers[i], changed = nil, true
	end
	rec.seen_m = m
	return changed
end

-- Returns true when the record was removed (the list slot now holds another unit).
local function refresh(unit)
	local rec = storage.turrets[unit]
	local e = rec.entity
	if not e.valid then
		remove_record(unit)
		return true
	end

	-- Even a silent transfer can retain the entity and unit number. A draw
	-- target on the new surface cannot be reused with the old viewer set.
	if rec.surface ~= e.surface_index or rec.force ~= e.force_index then
		remove_record(unit)
		mark_all_for_rescan()
		return true
	end

	-- Never include the contents of auxiliary inventories in the deficit.
	local inv = e.get_inventory(TURRET_INV)
	local m, value, first_stack, slots = 0, nil, nil, 0
	if disp_mode == "shot" and inv then
		slots = #inv
		if slots == 1 then
			local s = inv[1]
			if s.valid_for_read then m, first_stack = s.count, s end
		else
			m = inv.get_item_count()
		end
	else
		m = inv and inv.get_item_count() or 0
		value = m
	end

	local limit = rec.limit
	local level
	if text_mode then
		level = (m <= 1 and LEVEL_CRITICAL) or (m < limit and LEVEL_LOW) or LEVEL_NORMAL
		if level_hidden[level] then hide(rec) return false end
	elseif m >= limit then
		hide(rec)
		return false
	end

	local viewers_changed = update_viewers(rec, m)
	local viewers = rec.viewers
	if #viewers == 0 then hide(rec) return false end

	-- Count loaded rounds only when somebody will see them. The common one-slot
	-- path reuses the stack/count above; multi-slot inventories use one Lua pass.
	if disp_mode == "shot" then
		value = 0
		if first_stack then
			value = mag_size(first_stack.name) * (m - 1) + first_stack.ammo
		elseif m > 0 then
			for j = 1, slots do
				local s = inv[j]
				if s.valid_for_read then
					value = value + mag_size(s.name) * (s.count - 1) + s.ammo
				end
			end
		end
	end

	local obj = rec.obj
	if obj and not obj.valid then obj = nil end
	local value_changed = rec.value ~= value
	local level_changed = text_mode and rec.level ~= level
	if obj and not value_changed and not level_changed then
		if viewers_changed then obj.players = viewers end
		return false
	end

	if text_mode then
		local color = level_color[level]
		if not obj then
			rec.obj = rendering.draw_text{
				text = value,
				surface = rec.surface,
				target = e,
				color = color,
				players = viewers,
				only_in_alt_mode = true,
				scale = TEXT_SCALE,
				scale_with_zoom = true,
				alignment = "center",
			}
		else
			if value_changed then obj.text = value end
			if level_changed then obj.color = color end
			if viewers_changed then obj.players = viewers end
		end
		rec.value, rec.level = value, level
		return false
	end

	-- Icon modes: m < limit here.
	local r = m / limit
	local scale = disp_mode == "scaled-icon" and 1 / (1 + r) or 1
	local k, tint = r * 2, nil
	-- Both halves meet at the low colour, including its alpha. Only fade
	-- towards the fill limit, not towards an invisible midpoint.
	if k < 1 then
		k = 1 - k
		tint = {colorbase_r + k * crit_r, colorbase_g + k * crit_g, colorbase_b + k * crit_b, (colorbase_a + k * crit_a) / 2}
	else
		k = k - 1
		tint = {colorbase_r + k * norm_r, colorbase_g + k * norm_g, colorbase_b + k * norm_b, (colorbase_a + k * norm_a) * (1 - k) / 2}
	end
	if not obj then
		rec.obj = rendering.draw_sprite{
			sprite = ICON_SPRITE,
			surface = rec.surface,
			target = e,
			tint = tint,
			x_scale = scale,
			y_scale = scale,
			players = viewers,
			render_layer = ICON_LAYER,
			use_target_orientation = false,
		}
	else
		obj.color = tint
		obj.x_scale = scale
		obj.y_scale = scale
		if viewers_changed then obj.players = viewers end
	end
	rec.value, rec.level = value, nil
	return false
end

---------------------------------------------------------------------------
-- Events

on_tick = function()
	local list = storage.list
	local n = #list
	if n == 0 then set_tick_active(false) return end
	local budget = (storage.budget or period - 1) + n
	local count = math.floor(budget / period)
	storage.budget = budget - count * period
	local c = storage.cursor
	for _ = 1, count do
		local size = #list
		if size == 0 then break end
		if c > size then c = 1 end
		if not refresh(list[c]) then c = c + 1 end
	end
	storage.cursor = c
end

local function on_scan_tick(event)
	ensure_state()
	check_players(event.tick)
end

local function on_turret_built(event)
	local entity = event.entity or event.destination
	if not (entity and entity.valid and entity.type == "ammo-turret") then return end
	local unit = entity.unit_number
	if not unit then return end
	ensure_state()
	local surface_index = entity.surface_index
	local pos = entity.position
	local force = entity.force
	local own, friends = force.index, nil
	for pi, ps in pairs(storage.players) do
		if ps.tick and ps.surface == surface_index and not ps.set[unit] then
			local p = game.get_player(pi)
			local here = p and p.connected and p.surface_index == surface_index and p.position
			local dx, dy = here and pos.x - here.x, here and pos.y - here.y
			if here and dx * dx + dy * dy <= RADIUS_SQ then
				local pf = p.force
				if pf then
					local index = pf.index
					local visible = index == own
					if not visible then
						friends = friends or {}
						visible = friends[index]
						if visible == nil then
							visible = force.get_friend(pf)
							friends[index] = visible
						end
					end
					if visible then
						ps.set[unit] = true
						add_watch(unit, entity, pi)
					end
				end
			end
		end
	end
end

local function on_setting_changed(event)
	local name = event.setting
	if not name or name:sub(1, #SETTING_PREFIX) ~= SETTING_PREFIX then return end
	ensure_state()
	if event.setting_type == "runtime-per-user" then
		local ps = event.player_index and storage.players[event.player_index]
		local p = ps and game.get_player(event.player_index)
		if p then
			local factor = player_factor(p)
			if ps.factor ~= factor then
				ps.factor = factor
				for unit in pairs(ps.set) do
					local rec = storage.turrets[unit]
					if rec then rec.seen_m = nil end
				end
			end
		end
	else
		local old_period = period
		read_settings()
		if name == "nearby-ammo-update-per-second" then
			storage.budget = math.floor((storage.budget or 0) * period / old_period)
		else
			destroy_objects()
		end
	end
end

local function on_player_gone(event)
	ensure_state()
	drop_player(event.player_index)
end

local function on_friends_changed(event)
	ensure_state()
	-- The owner of a turret grants visibility to other_force, not vice versa.
	for _, player in pairs(event.other_force.connected_players) do
		local ps = storage.players[player.index]
		if ps then
			if not event.added then
				for unit in pairs(ps.set) do
					local rec = storage.turrets[unit]
					if rec and rec.force == event.force.index then
						ps.set[unit] = nil
						remove_watch(unit, player.index)
					end
				end
			end
			ps.tick = nil
		end
	end
end

local function on_teleported(event)
	local entity = event.entity
	if not (entity and entity.valid and entity.unit_number) then return end
	ensure_state()
	remove_record(entity.unit_number)
	on_turret_built(event)
end

script.on_init(function()
	read_settings()
	reset_state()
end)

script.on_load(function()
	read_settings()
	set_tick_active(storage.list ~= nil and #storage.list > 0)
end)

script.on_configuration_changed(function()
	read_settings()
	limit_cache, mag_size_cache = {}, {}
	reset_state()
end)

script.on_nth_tick(RESCAN_CHECK_TICKS, on_scan_tick)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_setting_changed)
script.on_event(defines.events.on_player_left_game, on_player_gone)
script.on_event(defines.events.on_player_removed, on_player_gone)
script.on_event(defines.events.on_player_changed_force, on_player_gone)
script.on_event(defines.events.on_player_changed_surface, on_player_gone)
script.on_event(defines.events.on_force_friends_changed, on_friends_changed)
script.on_event(defines.events.on_forces_merged, reset_state)

local turret_filter = {{filter = "type", type = "ammo-turret"}}
script.on_event(defines.events.on_built_entity, on_turret_built, turret_filter)
script.on_event(defines.events.on_robot_built_entity, on_turret_built, turret_filter)
script.on_event(defines.events.script_raised_built, on_turret_built, turret_filter)
script.on_event(defines.events.script_raised_revive, on_turret_built, turret_filter)
script.on_event(defines.events.on_entity_cloned, on_turret_built, turret_filter)
script.on_event(defines.events.on_space_platform_built_entity, on_turret_built, turret_filter)
script.on_event(defines.events.script_raised_teleported, on_teleported, turret_filter)
