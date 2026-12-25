-- Beta 8 normal: доказанные RCU-потребители, без изменения механик/характеристик.
local patch = {
	["atomic-bomb"] = {
		ingredients = {
			{ type = "item", name = "rocket-control-unit", amount = 10 },
			{ type = "item", name = "explosives", amount = 10 },
			{ type = "item", name = "uranium-235", amount = 30 },
			{ type = "item", name = "angels-rocket-booster", amount = 1 },
		},
	},
	["rocket-part"] = {
		ingredients = {
			{ type = "item", name = "rocket-control-unit", amount = 10 },
			{ type = "item", name = "low-density-structure", amount = 10 },
			{ type = "item", name = "rocket-fuel", amount = 10 },
			{ type = "item", name = "bob-rocket-engine", amount = 10 },
			{ type = "item", name = "bob-heat-shield-tile", amount = 10 },
		},
	},
	satellite = {
		ingredients = {
			{ type = "item", name = "low-density-structure", amount = 100 },
			{ type = "item", name = "rocket-fuel", amount = 50 },
			{ type = "item", name = "rocket-control-unit", amount = 100 },
			{ type = "item", name = "bob-rtg", amount = 10 },
			{ type = "item", name = "bob-battery-3", amount = 50 },
			{ type = "item", name = "bob-radar-5", amount = 5 },
		},
	},
	["radioisotope-thermoelectric-generator"] = {
		ingredients = {
			{ type = "item", name = "bob-insulated-cable", amount = 500 },
			{ type = "item", name = "rocket-control-unit", amount = 100 },
			{ type = "item", name = "bob-titanium-plate", amount = 100 },
			{ type = "item", name = "uranium-fuel-cell", amount = 100 },
		},
	},
	["satellite-battery"] = {
		ingredients = {
			{ type = "item", name = "bob-insulated-cable", amount = 100 },
			{ type = "item", name = "bob-large-accumulator-3", amount = 150 },
			{ type = "item", name = "rocket-control-unit", amount = 10 },
			{ type = "item", name = "power-switch", amount = 1 },
		},
	},
	["satellite-communications"] = {
		ingredients = {
			{ type = "item", name = "electric-engine-unit", amount = 10 },
			{ type = "item", name = "low-density-structure", amount = 20 },
			{ type = "item", name = "rocket-control-unit", amount = 10 },
			{ type = "item", name = "bob-roboport-4", amount = 5 },
			{ type = "item", name = "bob-beacon-3", amount = 5 },
		},
	},
	["satellite-flight-computer"] = {
		ingredients = {
			{ type = "item", name = "bob-advanced-processing-unit", amount = 300 },
			{ type = "item", name = "rocket-control-unit", amount = 100 },
		},
	},
	["satellite-thruster"] = {
		ingredients = {
			{ type = "item", name = "low-density-structure", amount = 50 },
			{ type = "item", name = "rocket-control-unit", amount = 10 },
			{ type = "item", name = "rocket-fuel", amount = 200 },
			{ type = "item", name = "bob-vehicle-motor-equipment", amount = 5 },
		},
	},
	["satellite-radar"] = {
		ingredients = {
			{ type = "item", name = "electric-engine-unit", amount = 10 },
			{ type = "item", name = "low-density-structure", amount = 20 },
			{ type = "item", name = "rocket-control-unit", amount = 30 },
			{ type = "item", name = "bob-radar-5", amount = 100 },
		},
	},
	["mirv-rocket"] = {
		ingredients = {
			{ type = "item", name = "atomic-bomb", amount = 20 },
			{ type = "item", name = "rocket-fuel", amount = 50 },
			{ type = "item", name = "rocket-control-unit", amount = 10 },
		},
	},
	["plutonium-atomic-bomb"] = {
		ingredients = {
			{ type = "item", name = "rocket-control-unit", amount = 20 },
			{ type = "item", name = "explosives", amount = 10 },
			{ type = "item", name = "bob-plutonium-239", amount = 10 },
		},
	},
	["radioisotope-thermoelectric-generator-thorium"] = {
		ingredients = {
			{ type = "item", name = "bob-thorium-fuel-cell", amount = 100 },
			{ type = "item", name = "bob-insulated-cable", amount = 500 },
			{ type = "item", name = "rocket-control-unit", amount = 100 },
			{ type = "item", name = "bob-titanium-plate", amount = 100 },
		},
	},
}
-- У ERP есть варианты без старшего робопорта, маяка или радара. Для них
-- меняем только процессоры: полный список Beta 8 вернул бы отключённые машины.
local items = data.raw.item
local no_ports = settings.startup['bobmods-logistics-disableroboports']
local alternative = {
	['satellite-communications'] = (no_ports and no_ports.value) or not items['bob-roboport-4'] or not items['bob-beacon-3'],
	['satellite-radar'] = not items['bob-radar-5'],
}
local bill = require("tweaks.recipe.fixed-bill")
for name, fields in pairs(patch) do
	local prototype = data.raw.recipe[name]
	if prototype and alternative[name] then
		bill.replace_items(name, {['processing-unit'] = 'rocket-control-unit'})
	elseif prototype then
		bill.apply(name, fields)
	end
end
