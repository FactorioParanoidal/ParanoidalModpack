-- Factorio 2.0.77 can leave ~0.000119 J after burnout: no flow, but status "working".
-- Clear only sub-millijoule residue; let the engine show its native no-fuel status/icon.
local M = {}
local NAME = "offshore-mk0-pump"
local EPSILON = 0.001 -- joules, not fuel or a usable per-tick energy reserve

function M.init()
	local pumps = {}
	for _, surface in pairs(game.surfaces) do
		for _, entity in pairs(surface.find_entities_filtered({ name = NAME })) do
			pumps[entity.unit_number] = entity
		end
	end
	storage.paranoidal_burner_pumps = pumps
end

local function tracked()
	-- Also covers an existing save after a code-only update without a version bump.
	if not storage.paranoidal_burner_pumps then M.init() end
	return storage.paranoidal_burner_pumps
end

local function built(event)
	local entity = event.entity or event.destination
	if entity and entity.valid and entity.name == NAME then
		tracked()[entity.unit_number] = entity
	end
end

local entities = require("controls.entity-events")
local filters = {{filter = "name", name = NAME}}
entities.built(built, filters)
entities.on(defines.events.on_entity_cloned, built, filters)

script.on_nth_tick(60, function()
	local pumps = tracked()
	for id, entity in pairs(pumps) do
		if not entity.valid or entity.name ~= NAME then
			pumps[id] = nil
		else
			local energy = entity.energy
			if energy > 0 and energy < EPSILON then
				local burner = entity.burner
				local inventory = burner and burner.remaining_burning_fuel == 0 and burner.inventory
				if inventory and inventory.is_empty() then entity.energy = 0 end
			end
		end
	end
end)

return M
