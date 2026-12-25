-- Paranoidal fork: energy.
-- 1. Perpetual-motion fixes (machine/generator chains that returned more energy than they took). Real balance of the
--    outputs includes the generator and keeps the direct conversion below 100% before station awards.
-- 2. The mechanical-force (MF) power plant of Yuoki Engines and the simple Yuoki steam machines are decoupled from
--    Yuoki materials and built from mid-game products of the build (user, 2026-10-24: generators/turbines/motors are
--    not near-end-game content). Heavy MF, Obninsk, Rheinsberg and TMFW stay in the late Yuoki branch.
-- 3. MF chain for the player (user, 2026-10-25): all MF engines burn fuel themselves and share the three modes of the
--    solid-fuel engine; MF is also consumed early (air scrubber, H-Metal forging); MF cannot be barrelled; the
--    Yuoki steam boilers and turbines (weaker than Bob's) are removed in removed-names.lua.
-- 4. MF is honest energy (user, 2026-10-26): no cold MF; electric motors make hot MF at ~96 %, every MF consumer needs
--    MF of at least 150 °C, the MF water pump is removed, big late consumers; Sol-Ray works day and night; the Yuoki
--    accumulators are three strong steps (compensator, AQE, crystal); the solar Stirling dish is a green-science panel.
local P = require("prototypes.paranoidal.lib")

-- Heater, turbine and engine outputs are declared once in engines/prototypes/recipes_mf.
for name, amount in pairs({ ye_rheins_HT = 380, ye_rheins_MT = 770, ye_rheins_LT = 1590 }) do -- LT was 100.3 %
	for _, r in pairs(P.recipe(name).results) do
		if r.name == "steam" then
			r.amount = amount
		end
	end
end

-- Research Center: JATMN's values instead of 208 MW / 440 pollution
local rc = P.entity("assembling-machine", "yie_science_blue_gen")
rc.energy_usage = "45MW"
rc.energy_source.emissions_per_minute = { pollution = 100 }

local mid = {
	["y-sfe"] = { { "bob-boiler-3", 1 }, { "engine-unit", 6 }, { "y-iron-case", 4 },
		{ "steel-plate", 20 }, { "bob-steel-gear-wheel", 12 } },
	["y-ffe"] = { { "bob-boiler-3", 2 }, { "engine-unit", 10 }, { "y-iron-case", 8 },
		{ "bob-steel-pipe", 16 }, { "bob-steel-bearing", 12 }, { "advanced-circuit", 8 } },
	ye_gasmotor = { { "y-ffe", 1 }, { "electric-engine-unit", 6 }, { "y-iron-case", 6 },
		{ "bob-steel-bearing", 16 }, { "advanced-circuit", 12 } },
	["y-seg"] = { { "bob-steam-engine-3", 1 }, { "electric-engine-unit", 4 }, { "y-iron-case", 6 },
		{ "steel-plate", 30 }, { "advanced-circuit", 8 }, { "y-winding", 12 } },
	["y-meg-s"] = { { "y-seg", 2 }, { "electric-engine-unit", 4 }, { "y-iron-case", 8 },
		{ "y-winding", 16 }, { "advanced-circuit", 12 }, { "bob-steel-bearing", 16 } },
	["y_bg-1"] = { { "bob-boiler-2", 1 }, { "engine-unit", 4 }, { "y-iron-case", 4 },
		{ "steel-plate", 20 }, { "electronic-circuit", 6 } },
	["y-notfall-generator-s2"] = { { "steel-plate", 10 }, { "bob-steel-gear-wheel", 4 }, { "copper-cable", 4 },
		{ "y-winding", 2 } },
	-- MF consumers of the mid game
	["y-electric-air-heater"] = { { "steel-plate", 10 }, { "y-iron-case", 2 }, { "electric-engine-unit", 1 },
		{ "advanced-circuit", 2 }, { "bob-steel-pipe", 4 } },
	["y-emotor-s"] = { { "electric-engine-unit", 2 }, { "y-iron-case", 2 }, { "y-winding", 2 }, { "copper-cable", 8 },
		{ "advanced-circuit", 1 } },
	-- solar Stirling dish: a green-science panel from what the player already has
	["y-stirling-solar-dish"] = { { "steel-plate", 5 }, { "iron-gear-wheel", 5 }, { "copper-cable", 10 },
		{ "electronic-circuit", 3 }, { "pipe", 4 } },
}
for name, ingredients in pairs(mid) do
	P.ingredients(name, ingredients)
end

-- Small Generator-P (primary output) had no recipe
local seg_p = table.deepcopy(P.recipe("y-seg"))
seg_p.name = "y-seg-p"
seg_p.results = { { type = "item", name = "y-seg-p", amount = 1 } }
seg_p.main_product = "y-seg-p"
data:extend({ seg_p })

-- Liquid- and gas-fuel engines: they took the fuel as a recipe ingredient while running on electricity (no fuel
-- pollution, 24-35 % of the fuel energy after zzzparanoidal raised the fuel values). Now the fuel is their energy source
-- (any fluid with a fuel value, pollution scaled by the fluid), fed through the centre of the north/south side, and
-- they craft the solid-fuel engine recipes: water + lubricant / water / dry -> 4 / 3.5 / 3 MF per craft of 3 MJ.
-- Fuel -> MF, lubricated / wet / dry: solid 95/83/71%, liquid 92/80/69%, gas 99/86/74%.
-- Their boxes are laid out here as pass-through pipes (inputs on the north/south
-- corners, MF output east/west): assembler-pipe-passthrough skips machines with input-output connections; its own
-- layout collided with the fuel connection (load error y-ffe, 2026-10-26).
local function fuel_engine(name, effectivity, pollution)
	local engine = P.entity("assembling-machine", name)
	local output, by_x = nil, {}
	for _, box in ipairs(engine.fluid_boxes) do
		if box.production_type == "output" then
			output = box
		else
			by_x[box.pipe_connections[1].position[1]] = box
		end
	end
	assert(output and by_x[0] and by_x[1] and by_x[-1], "Yuoki (Paranoidal): неожиданная конфигурация блоков для жидкости у " .. name)
	local function connections(a, b)
		return {
			{ flow_direction = "input-output", direction = a[3], position = { a[1], a[2] } },
			{ flow_direction = "input-output", direction = b[3], position = { b[1], b[2] } },
		}
	end
	local d = defines.direction
	output.pipe_connections = connections({ 1, 0, d.east }, { -1, 0, d.west })
	by_x[1].pipe_connections = connections({ 1, -1, d.north }, { 1, 1, d.south })
	by_x[-1].pipe_connections = connections({ -1, -1, d.north }, { -1, 1, d.south })
	by_x[1].base_level, by_x[-1].base_level = -1, -1
	engine.fluid_boxes = { output, by_x[1], by_x[-1] }
	engine.energy_source = {
		type = "fluid",
		burns_fluid = true,
		scale_fluid_usage = true,
		effectivity = effectivity,
		emissions_per_minute = { pollution = pollution },
		fluid_box = {
			volume = 200,
			production_type = "input",
			pipe_connections = {
				{ flow_direction = "input-output", direction = defines.direction.north, position = { 0, -1 } },
				{ flow_direction = "input-output", direction = defines.direction.south, position = { 0, 1 } },
			},
		},
		smoke = { { name = "smoke", deviation = { 0.65, -0.2 }, frequency = 1 } },
	}
	engine.crafting_categories = { "yrcat-mf1a" }
	engine.crafting_speed = 2
	engine.energy_usage = "6MW"
	engine.fast_replaceable_group = "yuoki-mf-engine"
end
fuel_engine("y-ffe", 0.82, 10)
fuel_engine("ye_gasmotor", 0.88, 8)
P.entity("assembling-machine", "y-sfe").energy_source.emissions_per_minute = { pollution = 12 }
P.entity("assembling-machine", "y-sfe").fast_replaceable_group = "yuoki-mf-engine" -- was "assembling-machine"
-- Yuoki fuels for these engines, on the scale of the build (Angels hydrogen 150 kJ / 0.1; corn oil like a bio oil)
for name, v in pairs({ y_hydrogen = { "150kJ", 0.1 }, ye_cornoil = { "150kJ", 0.5 } }) do
	local fluid = P.entity("fluid", name)
	fluid.fuel_value, fluid.emissions_multiplier = v[1], v[2]
end

-- Early MF consumers.
-- Air scrubber ("Fatmice"): at -2500 pollution/min for 1.25 MW it was 20 times the build's best filter. Now about the
-- Clowns filter of the same stage (CW 3: -125/min, 1.2 MW and filters) without consumables, but it needs MF: one small
-- electric motor or a tenth of an engine drives one scrubber. The fly ash is condensed into burnable fuel blocks.
local scrubber = P.entity("assembling-machine", "y-electric-air-heater")
scrubber.energy_usage = "200kW"
scrubber.energy_source.emissions_per_minute = { pollution = -150 }
scrubber.fast_replaceable_group = nil
-- Factorissimo adjusts native air removal only; this does not add module slots.
scrubber.effect_receiver = scrubber.effect_receiver or {}
scrubber.effect_receiver.uses_local_effects = true
local mixed_fuel = P.entity("item", "y-mixed-fuel")
mixed_fuel.fuel_categories, mixed_fuel.fuel_value = { "chemical" }, "4MJ" -- Factorio 2.1: fuel_categories
-- H-Metal forged with MF in an assembler: less steel and coal per H-Metal than the plain recipe.
local forged = table.deepcopy(P.recipe("yie_hard_metals"))
forged.name = "yie_hard_metals_mf"
forged.categories = { "crafting-with-fluid" } -- Factorio 2.1: category -> categories
forged.ingredients = P.list({ { "steel-plate", 3 }, { "coal", 2 }, { "y-mechanical-force", 2, "fluid" } })
forged.results = { { type = "item", name = "yie_hard_metals", amount = 2 } }
forged.main_product = "yie_hard_metals"
forged.localised_name = { "recipe-name.yie_hard_metals_mf" }
forged.order = (forged.order or "c1") .. "-mf"
data:extend({ forged })

-- MF is honest energy (2026-10-26). 1 MF at 150 °C carries 840 kJ.
-- Electric motors make hot MF at ~96 %: small 350 kW -> 0.4 MF/s, medium 3.5 MW -> 4 MF/s (was 350 kW for 4 cold MF/s).
P.entity("assembling-machine", "ye_emotor_m").energy_usage = "3.5MW"

-- Big late consumers: the Zeidon charger heats its blocks with MF, the crystalliser grows seeds with MF instead of
-- steam, the form press drives the mass Yuoki intermediates with MF.
P.upsert_ingredient("y_block_heat", { "y-mechanical-force", 20, "fluid" })
for _, name in ipairs({ "y-raw-fuelnium", "y-unicomp-raw" }) do
	P.upsert_ingredient(name, { "y-mechanical-force", 2, "fluid" })
end

-- Include the industrial machines and their hot recipes in both ownership and quality passes.
require("prototypes.paranoidal.industrial-power")

-- Efficiency modules in beacons lower the energy of a craft but not its MF/steam output: no consumption, speed
-- (it would be free once consumption is ignored) or productivity effect on any Yuoki recipe that makes MF or steam
-- (otherwise every MF chain exceeds 100 %).
local owned, foreign = {}, YUOKI_PARANOIDAL.foreign_recipes
YUOKI_PARANOIDAL.owned_recipes = owned
for name, recipe in pairs(data.raw.recipe) do
	if not foreign[name] then
		owned[name] = true
		-- no cold MF: every consumer takes MF of at least 150 °C
		for _, ing in pairs(recipe.ingredients or {}) do
			if ing.type == "fluid" and ing.name == "y-mechanical-force" then
				ing.minimum_temperature = 150
			end
		end
		for _, r in pairs(recipe.results or {}) do
			if r.type == "fluid" and r.name == "y-mechanical-force" and not r.temperature then
				error("Yuoki (Paranoidal): холодный результат MF в " .. name)
			end
			-- Keep checking all products: a cold MF result may follow steam.
			if r.type == "fluid" and (r.name == "y-mechanical-force" or r.name == "steam") then
				recipe.allow_consumption = false
				recipe.allow_speed = false
				recipe.allow_productivity = false
			end
		end
	end
end
