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
local function FullFuel(pack)
	local output = pack.name
	local fuel = data.raw.item[pack.source]
	local value = fuel and fuel.fuel_value and fuel.stack_size and util.parse_energy(fuel.fuel_value)
	local stack, acceleration, speed
	if value and value > 0 then
		stack, acceleration, speed = fuel.stack_size, fuel.fuel_acceleration_multiplier, fuel.fuel_top_speed_multiplier
	else
		log("BatteryElectricTrain: missing or non-combustible '"..pack.source.."'; using the base fuel reference.")
		value = util.parse_energy(pack.value)
		stack, acceleration, speed = pack.stack, pack.acceleration, pack.speed
	end
	local requested = settings.startup[setting_capacity_multiplier].value * vanilla_stacks * stack * value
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
		fuel_acceleration_multiplier = acceleration,
		fuel_top_speed_multiplier    = speed,
		stack_size	= 1,
		subgroup	= name_group_batteries,
		order		= "b",
	}
end

for _, pack in ipairs(require("prototypes.pack-tiers")) do
	data:extend({EmptyFuel(pack.name), FullFuel(pack)})
end
