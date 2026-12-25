-- Power ratings in MF/s at normal quality. 150 °C MF carries 840 kJ/unit.
local P = require("prototypes.paranoidal.lib")
local function machine(name) return P.entity("assembling-machine", name) end
local function generator(name, rate, efficiency)
	local g = P.entity("generator", name)
	g.fluid_usage_per_tick, g.effectivity = rate / 60, efficiency
end

generator("y-seg", 4, 0.95)
generator("y-seg-p", 4, 0.95)
generator("y-meg-s", 8, 0.97)
generator("y-beg", 16, 0.98)
generator("y-heg", 24, 0.99)
generator("ye_tfmw_generator-s", 24, 0.985)
P.entity("generator", "ye_tfmw_turbine-s").effectivity = 0.99
local direct = P.entity("burner-generator", "y_bg-1")
direct.max_power_output, direct.burner.effectivity = "2.4MW", 0.65
machine("y-1stirling-engine").energy_source.effectivity = 0.75
-- 5.04 MW of MF from 5.362 MW electric; 27.16 MW of steam from 28 MW / 0.98.
machine("ye_mfheatmotor_m").energy_usage = "5362kW"
local heater = machine("ye_overheater").energy_source
heater.effectivity, heater.emissions_per_minute = 0.98, { pollution = 40 }
P.entity("solar-panel", "y_alien_solar").production = "3MW"
P.entity("solar-panel", "y_alien_solar2").production = "6MW"

-- Charge the windings and base machines once. A huge unit adds one medium to a big one.
P.upsert_ingredient("y-beg", {"y-meg-s", 2})
P.ingredients("y-heg", {{"y-beg", 1}, {"y-meg-s", 1}, {"y-basic-t2-mf", 4}, {"y-chip-2", 10},
	{"y_blocked_capa", 10}, {"y-bluegear", 8}, {"y_rwtechsign", 12}})
P.upsert_ingredient("y-1stirling-engine", {"engine-unit", 2})
P.upsert_ingredient("ye_mfheatmotor_m", {"y-heat-pipe", 10})
P.upsert_ingredient("ye_overheater", {"bob-heat-exchanger-3", 2})
P.upsert_ingredient("ye_tfmw_generator-s", {"y-heg", 1})
P.upsert_ingredient("ye_tfmw_turbine-s", {"bob-steam-turbine-3", 1})
P.upsert_ingredient("y-obninsk-reactor", {"y-basic-t2-mf", 17})
P.upsert_ingredient("y_obninsk_mc", {"y-basic-t2-mf", 8})
for _, name in ipairs({"y_alien_solar", "y_alien_solar2"}) do
	for _, ingredient in ipairs(P.recipe(name).ingredients) do ingredient.amount = ingredient.amount * 2 end
end
-- Reputation alone can be made from electricity. Require actual material for every trade.
P.upsert_ingredient("y-fuel-cell-c", {"y-raw-fuelnium", 20})

local motor, alternator = "y-industrial-gas", "y-industrial-mf"
local additive = "y-mf-additive"
local function build(name, subgroup, order, ingredients, seconds)
	return {type = "recipe", name = name, enabled = false, subgroup = subgroup, order = order,
		energy_required = seconds, ingredients = P.list(ingredients), results = P.list({{name, 1}}), main_product = name}
end
local function badge(item, tint)
	return {{icon = item.icon, icon_size = item.icon_size or 64, tint = tint},
		{icon = "__Yuoki__/graphics/icons/chip2-icon.png", icon_size = 96, scale = 0.14, shift = {-8, -8}}}
end
local function recolor(node, tint)
	if node.filename and not node.draw_as_shadow and not node.draw_as_light then node.tint = tint; return end
	for _, child in pairs(node) do if type(child) == "table" then recolor(child, tint) end end
end
local function industrial(kind, donor, name, tint, ingredients)
	local entity = table.deepcopy(P.entity(kind, donor))
	local item = table.deepcopy(P.entity("item", donor))
	item.name, item.place_result, item.order = name, name, (item.order or donor) .. "-industrial"
	item.icons = badge(item, tint)
	item.icon, item.icon_size = nil, nil
	entity.name, entity.minable.result = name, name
	entity.icon, entity.icon_size, entity.icons = nil, nil, table.deepcopy(item.icons)
	entity.max_health = entity.max_health * 2
	recolor(entity.graphics_set and entity.graphics_set.animation or entity.pictures, tint)
	local recipe = build(name, P.recipe(donor).subgroup or item.subgroup, item.order, ingredients, 60)
	data:extend({item, entity, recipe})
	return entity
end

local powder = {type = "item", name = additive, stack_size = 200, subgroup = P.entity("item", "yie_hard_metals").subgroup,
	order = "z-mf", icons = badge(P.entity("item", "y-raw-fuelnium"), {0.35, 0.95, 1})}
local mix = build(additive, powder.subgroup, powder.order, {{"y-raw-fuelnium", 1}, {"y-coal-dust", 4}, {"y-orange-stuff", 2}}, 4)
mix.results[1].amount, mix.allow_productivity = 40, false
data:extend({powder, mix})

local engine = industrial("assembling-machine", "ye_gasmotor", motor, {0.36, 0.88, 1}, {
	{"ye_gasmotor", 2}, {"y-basic-t2-mf", 6}, {"y-chip-2", 12}, {"y_structure_element", 32},
	{"y-bluegear", 12}, {"ye_science_blue", 8}})
engine.crafting_speed, engine.energy_usage = 4, "12MW"
engine.energy_source.effectivity = 0.995 / 1.12
engine.energy_source.emissions_per_minute = { pollution = 6 }
engine.crafting_categories = {}
local dynamo = industrial("generator", "y-heg", alternator, {0.45, 0.92, 1}, {
	{"y-heg", 1}, {"y-meg-s", 1}, {"y-basic-t2-mf", 6}, {"y_blocked_capa", 18},
	{"y-chip-2", 16}, {"ye_science_blue", 12}})
generator(alternator, 32, 0.995)
dynamo.fast_replaceable_group = "yuoki-industrial-mf"
P.entity("generator", "y-heg").fast_replaceable_group = dynamo.fast_replaceable_group

-- A dedicated category prevents a faster recipe from running in a cheaper engine.
local function cycle(owner, name, template, ingredients, amount, time)
	local recipe = table.deepcopy(P.recipe(template))
	recipe.name, recipe.categories, recipe.enabled = name, {name}, false
	recipe.localised_name = {"recipe-name." .. name}
	recipe.order, recipe.energy_required = "z-" .. name, time
	recipe.ingredients, recipe.results[1].amount = P.list(ingredients), amount
	owner.crafting_categories[#owner.crafting_categories + 1] = name
	data:extend({{type = "recipe-category", name = name}, recipe})
end
cycle(engine, "y-industrial-cycle", "y-mf1a", {{"water", 80, "fluid"}, {"lubricant", 2, "fluid"}, {additive, 1}}, 16, 4)
-- Keep the old 50 MF cycle and both MOX modes intact, including their fuel/time costs.
-- The calibrated cycles use 42 MJ of output per batch, at 88% and 96% of the two fuel inputs.
local function calibrated(id, recipe, pollution, input, efficiency)
	local reactor = machine(id)
	reactor.energy_source.emissions_per_minute = { pollution = pollution }
	cycle(reactor, recipe, "y_reactor_mf1", {{"water", 500, "fluid"}, {additive, 1}}, 50, 42 / (input * efficiency))
end
calibrated("y-obninsk-reactor", "y-reactor-boost", 120, 60, 0.88)
calibrated("y_obninsk_mc", "y-reactor-mc-boost", 60, 50, 0.96)
