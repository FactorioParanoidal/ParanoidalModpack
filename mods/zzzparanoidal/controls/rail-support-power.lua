-- Кабель в опорах эстакадных рельсов: после исследования paranoidal-rail-support-power на каждой опоре
-- силы стоит скрытый столб без зоны питания; столбы соседних опор соединяются проводами (data:
-- tweaks/custom/elevated-rail-supports.lua). Без elevated-rails модуль ничего не регистрирует.
local M = {}

local TECH = "paranoidal-rail-support-power"
local POLE_BY_SUPPORT = {
	["rail-support"] = "paranoidal-rail-support-pole-1",
	["paranoidal-rail-support-2"] = "paranoidal-rail-support-pole-2",
	["paranoidal-rail-support-3"] = "paranoidal-rail-support-pole-3",
}
local is_lab = require("controls.sandbox-surface")
local SUPPORT_NAMES, POLE_NAMES, IS_POLE = {}, {}, {}
for support, pole in pairs(POLE_BY_SUPPORT) do
	SUPPORT_NAMES[#SUPPORT_NAMES + 1] = support
	POLE_NAMES[#POLE_NAMES + 1] = pole
	IS_POLE[pole] = true
end

local function active()
	return script.active_mods["elevated-rails"] and prototypes.entity["paranoidal-rail-support-pole-1"] ~= nil
end

-- support unit_number -> hidden pole
local function poles()
	storage.rail_support_poles = storage.rail_support_poles or {}
	return storage.rail_support_poles
end

local function powered(force)
	local tech = force and force.valid and force.technologies[TECH]
	return tech and tech.researched or false
end

local function remove(unit_number)
	local list = poles()
	local pole = list[unit_number]
	if pole and pole.valid then pole.destroy() end
	list[unit_number] = nil
end

local function attach(support)
	if not (support and support.valid) then return end
	local name = POLE_BY_SUPPORT[support.name]
	if not name then return end
	local id = support.unit_number
	if not id then return end
	local current = poles()[id]
	if not powered(support.force) then
		if current then remove(id) end
		return
	end
	if current and current.valid and current.name == name and current.force == support.force
		and current.surface == support.surface then
		local p, s = current.position, support.position
		if p.x == s.x and p.y == s.y then return end
	end
	local surface, position, force = support.surface, support.position, support.force
	-- Do not remove another force's helper or a nearby displaced pole. A
	-- replacement's predecessor can survive until on_object_destroyed.
	local nearby = surface.find_entities_filtered{name = POLE_NAMES, position = position, radius = 0.1, force = force}
	local pole = surface.create_entity{
		name = name,
		position = position,
		force = force,
		create_build_effect_smoke = false,
	}
	if not pole then return end
	pole.destructible = false
	-- These helpers have an empty collision mask. Create first: a refused
	-- move must not tear down the existing network on its own.
	if current then remove(id) end
	for _, stale in pairs(nearby) do
		if stale.valid and stale ~= pole then
			local p = stale.position
			if p.x == position.x and p.y == position.y then stale.destroy() end
		end
	end
	poles()[id] = pole
	script.register_on_object_destroyed(support)
end

local function detach_force(force)
	for id, pole in pairs(poles()) do
		if not pole.valid then
			poles()[id] = nil
		elseif pole.force == force then
			remove(id)
		end
	end
end

local function sync_force(force)
	if not (force and force.valid) then return end
	if not powered(force) then
		detach_force(force)
		return
	end
	for _, surface in pairs(game.surfaces) do
		for _, support in pairs(surface.find_entities_filtered{name = SUPPORT_NAMES, force = force}) do
			attach(support)
		end
	end
end

-- on_init / on_configuration_changed: mod added mid-game, research state changed, prototypes changed.
function M.sync()
	if not active() then return end
	for id, pole in pairs(poles()) do
		if not pole.valid then poles()[id] = nil end
	end
	-- One query per surface, including unpowered supports whose old pole must go.
	for _, surface in pairs(game.surfaces) do
		for _, support in pairs(surface.find_entities_filtered{name = SUPPORT_NAMES}) do
			attach(support)
		end
	end
end

-- Preserve earlier zzz handlers, as the other modules do.
local function on(event, callback)
	local previous = script.get_event_handler(event)
	script.on_event(event, function(e)
		if previous then previous(e) end
		callback(e)
	end)
end

-- Blueprint Sandboxes changes both supports and existing poles in place in
-- its setting handler. Mod callback order is not assumed: reconcile afterwards.
local function sync_labs(event)
	local due = storage.rail_support_labs_due
	if not due or event.tick < due then return end
	storage.rail_support_labs_due = nil
	for _, surface in pairs(game.surfaces) do
		if is_lab(surface) then
			for _, support in pairs(surface.find_entities_filtered{name = SUPPORT_NAMES}) do
				attach(support)
			end
		end
	end
end

function M.install()
	if not active() then return end
	if script.active_mods["blueprint-sandboxes"] then
		on(defines.events.on_runtime_mod_setting_changed, function(e)
			if e.setting == "bpsb-isolation-level" then storage.rail_support_labs_due = e.tick + 1 end
		end)
		on(defines.events.on_tick, sync_labs)
	end
	local entities = require("controls.entity-events")
	local supports = {{filter = "type", type = "rail-support"}}
	entities.built(function(e) attach(e.entity) end, supports)
	local clones = {supports[1]}
	for _, name in ipairs(POLE_NAMES) do
		if prototypes.entity[name] then clones[#clones + 1] = {filter = "name", name = name} end
	end
	entities.on(defines.events.on_entity_cloned, function(e)
		local copy = e.destination
		if not (copy and copy.valid) then return end
		-- A cloned support gets its own managed pole. Its source's helper can
		-- also be cloned by the engine, in either order; never keep that copy.
		if IS_POLE[copy.name] then copy.destroy() else attach(copy) end
	end, clones)
	on(defines.events.script_raised_teleported, function(e) attach(e.entity) end)
	on(defines.events.on_forces_merged, function(e) sync_force(e.destination) end)
	on(defines.events.on_object_destroyed, function(e)
		if e.type == defines.target_type.entity and storage.rail_support_poles and storage.rail_support_poles[e.useful_id] then
			remove(e.useful_id)
		end
	end)
	on(defines.events.on_research_finished, function(e)
		if e.research.name == TECH then sync_force(e.research.force) end
	end)
	on(defines.events.on_research_reversed, function(e)
		if e.research.name == TECH then sync_force(e.research.force) end
	end)
	on(defines.events.on_technology_effects_reset, function(e) sync_force(e.force) end)
end

return M
