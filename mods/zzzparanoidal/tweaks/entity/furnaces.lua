require("__zzzparanoidal__.paralib")
-- подкрутка печек чтобы использовать рецепт со шлаком
data.raw["furnace"]["stone-furnace"].result_inventory_size = 2
data.raw["furnace"]["steel-furnace"].result_inventory_size = 2
local fluid_furnace = data.raw.furnace["bob-fluid-furnace"]
if fluid_furnace then fluid_furnace.result_inventory_size = math.max(fluid_furnace.result_inventory_size, 2) end
data.raw["furnace"]["electric-furnace"].result_inventory_size = 2
data.raw["furnace"]["bob-electric-furnace-2"].result_inventory_size = 2
data.raw["furnace"]["bob-electric-furnace-3"].result_inventory_size = 2

--Исправление загрязнения для отстойника и факельной стойки
data.raw["furnace"]["angels-clarifier"].energy_source.emissions_per_minute = { pollution = 75 }
data.raw["furnace"]["angels-flare-stack"].energy_source.emissions_per_minute = { pollution = 75 }

-- Factorio 2.1 требует выходной слот даже для служебного результата с вероятностью 0.
data.raw["furnace"]["angels-clarifier"].result_inventory_size = 1
data.raw["furnace"]["angels-flare-stack"].result_inventory_size = 1

-- Иконки и графика зарядников BET 1–3 — tweaks/entity/battery-electric-train-chargers.lua (data-updates).

-- super_charger стоит как "4" сразу за bet-charger-3 (order "b"); низкоприоритетные — после него
for _, name in ipairs({ "bet-charger-tertiary-1", "bet-charger-tertiary-2", "bet-charger-tertiary-3" }) do
	if data.raw.item[name] then
		data.raw.item[name].order = "c"
	end
end

