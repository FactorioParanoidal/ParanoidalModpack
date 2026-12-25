local function MakeLocomotive()
	local loc = {
		type = "item-with-entity-data",
		name = name_locomotive,
		icon = graphics_path..name_locomotive.."-icon.png",
		icon_size = 64,
		subgroup = "train-transport",
		order = "c[rolling-stock]-a[locomotive_bet]",
		place_result = name_locomotive,
		stack_size = 5,
	}

	-- SchallTransportGroup compatibility
	if mods["SchallTransportGroup"] then
		loc.subgroup = "vehicles-railway"
		loc.order = "a[train-system]-fb[battery-locomotive]"
	end

	return loc
end

local function MakeCharger(name)
	return {
		type = "item",
		name = name,
		icon = graphics_path..name.."-icon.png",
		icon_size = 32,
		subgroup = name_group_chargers,
		order = "b",
		place_result = name,
		stack_size = 50,
	}
end

data:extend({
	MakeLocomotive(),
	MakeCharger(name_chg1),
	MakeCharger(name_chg2),
	MakeCharger(name_chg3),
	MakeCharger(name_chg1t),
	MakeCharger(name_chg2t),
	MakeCharger(name_chg3t),
})


local function EmptyFuel(output)
	return {
		type		= "item",
		name		= output.."-empty",
		icon		= graphics_path..output.."-empty-icon.png",
		icon_size	= 64,
		stack_size	= 1,
		subgroup	= name_group_batteries,
		order		= "a",
	}
end

local vanilla_stacks = 3
local vloc = data.raw["locomotive"]["locomotive"]
local source = vloc and vloc.energy_source
if source and source.type == "burner" and (source.fuel_inventory_size or 0) > 0 then
	vanilla_stacks = source.fuel_inventory_size
end

-- The empty-pack recipe spends one battery per 4 MJ. Bound the energy and
-- its cost together if another mod has enlarged the fuel inventory or stacks.
local maximum_energy = 65535 * 4000000
local function FullFuel(infuel, output)
	local requested = settings.startup[setting_capacity_multiplier].value * vanilla_stacks * infuel.stack_size * util.parse_energy(infuel.fuel_value)
	local energy = math.max(1, math.min(requested, maximum_energy))
	if requested > maximum_energy then log("BatteryElectricTrain: limiting " .. output .. " to the recipe amount range") end
	return {
		type		= "item",
		name		= output.."-full",
		icon		= graphics_path..output.."-full-icon.png",
		icon_size	= 64,
		burnt_result	= output.."-empty",
		fuel_categories	= {name_cat_fuel_battery},
		fuel_value	= string.format("%.0fJ", energy),
		fuel_acceleration_multiplier = infuel.fuel_acceleration_multiplier,
		fuel_top_speed_multiplier    = infuel.fuel_top_speed_multiplier,
		stack_size	= 1,
		subgroup	= name_group_batteries,
		order		= "b",
	}
end

local items = data.raw["item"]

local function AddFuel(input, output, fval, mulacc, multop, stacksize)
	local infuel = items[input]

	if not (infuel and infuel.fuel_value and infuel.stack_size and util.parse_energy(infuel.fuel_value) > 0) then
		log("BatteryElectricTrain: missing or non-combustible '"..input.."'; using the base fuel reference.")
		infuel = {
			fuel_value = fval,
			fuel_acceleration_multiplier = mulacc,
			fuel_top_speed_multiplier = multop,
			stack_size = stacksize,
		}
	end

	data:extend({
		EmptyFuel(output),
		FullFuel(infuel, output),
	})
end

for _, pack in ipairs(require("prototypes.pack-tiers")) do
	AddFuel(pack.source, pack.name, pack.value, pack.acceleration, pack.speed, pack.stack)
end
