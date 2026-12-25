-- Базовые связи науки по финальному normal-дампу Beta 8.
-- После OV.execute. Эффекты 2.0 сохраняем, кроме переноса открытия спутника.
-- Цемент III–IV переносится вместе с фиолетовой наукой, иначе возникает цикл.
-- In Industries tech mode keep its science tree and the silo unlock for the launch trigger.
if mods["angelsindustries"] and angelsmods.industries.tech then return end
local prerequisites = {
	["stone-wall"] = {},
	["military-science-pack"] = { "military-2", "stone-wall", "gun-turret" },
	["production-science-pack"] = {
		"advanced-material-processing-2", "automation-2", "angels-stone-smelting-4", "electric-engine",
	},
	["angels-stone-smelting-3"] = {
		"angels-powder-metallurgy-3", "angels-stone-smelting-2", "angels-aluminium-smelting-1",
	},
	["angels-stone-smelting-4"] = { "angels-stone-smelting-3", "angels-titanium-smelting-1" },
	["space-science-pack"] = { "rocket-silo", "bob-rtg", "bob-battery-3", "bob-radar-5" },
}

-- Space Age branch: space science is made on a space platform, so it comes after the platform (none without it).
if data.raw.technology["space-platform"] then
	table.insert(prerequisites["space-science-pack"], "space-platform")
end

if mods["qol_research"] then
	for _, category in ipairs({ "crafting-speed", "inventory-size", "mining-speed", "movement-speed", "player-reach" }) do
		prerequisites["qol-" .. category .. "-1-1"] = {}
	end
end

local research = require("tweaks.technology.finite-research")
local units = {
	["stone-wall"] = { count = 10, time = 10, ingredients = { { "automation-science-pack", 1 } } },
	["angels-stone-smelting-3"] = {
		count = 50, time = 30,
		ingredients = { { "automation-science-pack", 1 }, { "logistic-science-pack", 1 }, { "chemical-science-pack", 1 } },
	},
	["angels-stone-smelting-4"] = {
		count = 200, time = 30,
		ingredients = { { "automation-science-pack", 1 }, { "logistic-science-pack", 1 }, { "chemical-science-pack", 1 } },
	},
	["space-science-pack"] = {
		count = 2000, time = 30,
		ingredients = {
			{ "automation-science-pack", 1 }, { "logistic-science-pack", 1 }, { "chemical-science-pack", 1 },
			{ "production-science-pack", 1 }, { "utility-science-pack", 1 },
		},
	},
}
-- Переход цемент III → IV → фиолетовая наука неделим: не оставлять у
-- цемента прежнее требование фиолетовой науки при изменении обратного ребра.
local cement = {"angels-stone-smelting-3", "angels-stone-smelting-4", "production-science-pack"}
for _, name in ipairs(cement) do
	local technology = data.raw.technology[name]
	if not technology or technology.max_level == "infinite" or not research.available(name, prerequisites[name], units[name]) then
		for _, id in ipairs(cement) do prerequisites[id], units[id] = nil, nil end
		break
	end
end
local installed = research.batch(prerequisites, units)

-- В Beta 8 исследование космической науки открывало спутник, а не наоборот.
-- Если не получилось установить цену вместо триггера, оставляем запуск доступным.
local space, silo = installed["space-science-pack"], data.raw.technology["rocket-silo"]
if space and silo and silo.max_level ~= "infinite" and data.raw.recipe["satellite"] then
	require("tweaks.technology.unlock-batch").move("satellite", silo.name, space.name)
end
