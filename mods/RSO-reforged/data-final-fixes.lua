-- Other mods may list planets or resource entities RSO must leave to the vanilla generator
-- (data.rso_ignore_planets[name] = true, data.rso_ignore_resource_entities[name] = true).
data.rso_ignore_planets = data.rso_ignore_planets or {}
data.rso_ignore_resource_entities = data.rso_ignore_resource_entities or {}
local ignored_resources = data.rso_ignore_resource_entities
local ignored_planets = data.rso_ignore_planets

-- Planet properties take expression NAMES, not bodies. Preserve the original local
-- scope only when an ignored planet would inherit a resource property we replace.
local ignored_maps = {}
for name, planet in pairs(data.raw.planet) do
	if ignored_planets[name] then ignored_maps[#ignored_maps + 1] = planet end
end
local saved = {}
local function preserve_resource(name, autoplace)
	if #ignored_maps == 0 or saved[name] then return end
	saved[name] = true
	for _, prop in ipairs({"probability", "richness"}) do
		local value = autoplace[prop .. "_expression"]
		-- AutoplaceSpecification uses its probability expression when richness is omitted.
		if prop == "richness" and value == nil then value = autoplace.probability_expression end
		local key = "entity:" .. name .. ":" .. prop
		local ref = value
		for _, planet in ipairs(ignored_maps) do
			local settings = planet.map_gen_settings or {}
			local overrides = settings.property_expression_names or {}
			if value ~= nil and overrides[key] == nil then
				if type(value) == "string" and ref == value then
					local stem = "rso-preserved-" .. prop .. "-" .. name
					ref = stem
					while data.raw["noise-expression"][ref] or ref == value do ref = ref .. "-original" end
					data:extend({{type = "noise-expression", name = ref, expression = value,
						local_expressions = autoplace.local_expressions and table.deepcopy(autoplace.local_expressions),
						local_functions = autoplace.local_functions and table.deepcopy(autoplace.local_functions)}})
				end
				overrides[key] = ref
				settings.property_expression_names = overrides
				planet.map_gen_settings = settings
			end
		end
	end
end

-- The vanilla autoplace of resources is switched off: RSO places the configured ones with its own
-- noise expressions (prototypes/noise.lua), the others are not placed. The autoplace stays
-- defined, so the map generator sliders keep working.
for name, resource in pairs(data.raw.resource) do
	local autoplace = resource.autoplace
	if autoplace and autoplace.tile_restriction == nil and not ignored_resources[name] then
		preserve_resource(name, autoplace)
		autoplace.richness_expression = "0"
		autoplace.probability_expression = "0"
	end
end

-- planet overrides of the form "entity:<name>:<property>"
for planet_name, planet in pairs(data.raw.planet) do
	local names = planet.map_gen_settings and planet.map_gen_settings.property_expression_names
	if names and not ignored_planets[planet_name] then
		for key in pairs(names) do
			local entity, prop = key:match("^entity:([^:]+):([^:]+)$")
			local resource = entity and data.raw.resource[entity]
			if (prop == "probability" or prop == "richness") and resource and not ignored_resources[entity]
				and not (resource.autoplace and resource.autoplace.tile_restriction) then
				names[key] = 0
			end
		end
	end
end

-- The vanilla autoplace of enemy bases is switched off too: RSO places its spawners and worms with
-- noise expressions (prototypes/noise.lua). Enemies of Big Monsters and of the mferrari library
-- (bosses, giant worms) keep their own placement: those mods own them (Big Monsters has no autoplace
-- for its giant worms in the Paranoidal fork), as Paranoidal-Rampant treats
-- them (libs/ForeignEnemies.lua).
local FOREIGN_ENEMY_PREFIXES = {"bm-", "bm_", "maf", "mf_"}

local function is_foreign(name)
	for _, prefix in ipairs(FOREIGN_ENEMY_PREFIXES) do
		if name:sub(1, #prefix) == prefix then return true end
	end
	return false
end

for name, spawner in pairs(data.raw["unit-spawner"]) do
	if spawner.autoplace and not is_foreign(name) then spawner.autoplace.probability_expression = "0" end
end
for name, turret in pairs(data.raw.turret) do
	if turret.subgroup == "enemies" and turret.autoplace and not is_foreign(name) then
		turret.autoplace.probability_expression = "0"
	end
end

require("prototypes.noise")(ignored_resources, ignored_planets, preserve_resource)

-- No decoratives on and next to ore tiles and wells; no trees and rocks on them with
-- rso-remove-trees.
local function keep_off_ore(prototypes, free)
	for _, prototype in pairs(prototypes or {}) do
		local autoplace = prototype.autoplace
		if autoplace and autoplace.probability_expression ~= nil then
			local chance = autoplace.probability_expression
			if type(chance) == "boolean" then chance = chance and 1 or 0 end
			autoplace.probability_expression = "(" .. tostring(chance) .. ") * " .. free
		end
	end
end
keep_off_ore(data.raw["optimized-decorative"], "rso_free_decor")
if settings.startup["rso-remove-trees"].value then
	keep_off_ore(data.raw.tree, "rso_free")
	keep_off_ore(data.raw["simple-entity"], "rso_free")
end
