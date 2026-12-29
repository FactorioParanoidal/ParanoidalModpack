-- Copyright (c) 2024 Kirazy. See LICENSE in the project directory.
local intermodal = mods["IntermodalContainers"]
if not (intermodal or mods["DeadlockCrating"]) then return end
local logistics = reskins.bobs and reskins.bobs.triggers.logistics
local skin_entities = not logistics or logistics.entities ~= false
local skin_technologies = not logistics or logistics.technologies ~= false
if not (skin_entities or skin_technologies) then return end

local deadlock = require("__reskins-compatibility__.prototypes.functions.deadlock")
local inputs = {
	type = "assembling-machine", base_entity_name = "assembling-machine-1", mod = "compatibility",
	particles = { big = 1, medium = 2 }, make_icons = false, make_remnants = false,
}
-- Intermodal replaces the machines, not the standalone crate items.
local root = intermodal and "__IntermodalContainers__" or "__DeadlockCrating__"
local stem = root .. "/graphics/icons/mipmaps/crating-icon"
local prefix = intermodal and "ic-containerization-" or "deadlock-crating-"
local tiers = {}
for tier = 1, 5 do tiers[prefix .. "machine-" .. tier] = tier end
for name, tier in pairs(tiers) do
	local entity = skin_entities and data.raw[inputs.type][name]
	local tech = skin_technologies and data.raw.technology[prefix .. tier]
	local mask = tech and tech.icons and tech.icons[2]
	if mask or entity then
		inputs.tint = deadlock.machine_tint(tier)
		if mask then mask.tint = inputs.tint end
		if entity then deadlock.machine(name, entity, tier, inputs, stem) end
	end
end

if not skin_entities or not mods["DeadlockCrating"] then return end
for name in pairs(data.raw.item) do
	local item_name = name:match("^deadlock%-crate%-(.+)$")
	local item = item_name and data.raw.item[item_name]
	if item then deadlock.crate(item) end
end
