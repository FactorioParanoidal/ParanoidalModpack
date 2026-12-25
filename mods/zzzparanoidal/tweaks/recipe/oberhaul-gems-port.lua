-- Порт Oberhaul gems2.lua + gems.lua (1.1, в 2.0 не портированы).
--   gems2: стоимость/энергия ступеней огранки bob-<gem>-3/4/5 как в 1.1.
--   gems:  рецепты Liquify <gem> (руда самоцвета → Crystal dust), в 1.1 default ON.
-- Имена 1.1→2.0: <gem>-ore→bob-<gem>-ore, <gem>-N→bob-<gem>-N, grinding/polishing-*→bob-*,
-- crystal-dust→angels-crystal-dust, geode-processing-2→angels-geode-processing-2.
require("__zzzparanoidal__.paralib")

local gems = { "ruby", "sapphire", "emerald", "amethyst", "topaz", "diamond" }
local bill = require("tweaks.recipe.fixed-bill")
local function item(name, amount) return {type = "item", name = name, amount = amount} end

-- ── gems2: огранка ───────────────────────────────────────────
-- Категории/unlock-техи/инструменты — 2.0, не трогаем. Значения — из 1.1.
local gem5_energy = { ruby = 17.5 } -- остальные = 20

for _, g in ipairs(gems) do
	local prefix = "bob-" .. g .. "-"
	local raw, cut, polished = prefix .. "3", prefix .. "4", prefix .. "5"
	bill.apply(raw, {time = 2.5, ingredients = {item(prefix .. "ore", 5)}, results = {item(raw, 4)}})
	bill.apply(cut, {time = 5.5, results = {item(cut, 1)}, ingredients = {
		item(raw, 5), item("bob-grinding-wheel", 1), {type = "fluid", name = "water", amount = 10},
	}})
	bill.apply(polished, {time = gem5_energy[g] or 20, results = {item(polished, 1)}, ingredients = {
		item(cut, 5), item("bob-polishing-wheel", 1), item("bob-polishing-compound", 1),
	}})
end

-- ── gems: ликвефакция ────────────────────────────────────────
-- Только при наличии руд самоцветов (bobores) и crystal-dust (angelsrefining).
local dust = data.raw.item["angels-crystal-dust"]
if dust and data.raw.technology["angels-geode-processing-2"] and data.raw["recipe-category"]["angels-ore-refining-t1"]
	and data.raw["item-subgroup"]["bob-gems-ore"] then
	local order = { ruby = "a", sapphire = "b", emerald = "c", amethyst = "d", topaz = "e", diamond = "f" }
	for _, g in ipairs(gems) do
		local ore = data.raw.item["bob-" .. g .. "-ore"]
		if ore and not data.raw.recipe["ober-liquify-" .. g] then
			local recipe = {
				type = "recipe",
				name = "ober-liquify-" .. g,
				-- 1.1 ore-sorting; в 2.0 здесь живёт geode→crystal-dust
				categories = {"angels-ore-refining-t1"},
				energy_required = 1,
				enabled = false,
				ingredients = { { type = "item", name = ore.name, amount = 1 } },
				results = { { type = "item", name = dust.name, amount = 5 } },
				subgroup = "bob-gems-ore",
				order = (order[g] or "z") .. "-0",
				localised_name = { "", { "item-name." .. ore.name }, " → ", { "item-name." .. dust.name } },
			}
			if dust.icon and ore.icon then -- наложение crystal-dust + руда самоцвета (как в 1.1)
				recipe.icons = {
					{ icon = dust.icon, icon_size = dust.icon_size or 32, scale = 1 },
					{ icon = ore.icon, icon_size = ore.icon_size or 32, scale = 0.5, shift = { -9, -9 } },
				}
			end
			data:extend({ recipe })
			paralib.bobmods.lib.tech.add_recipe_unlock("angels-geode-processing-2", "ober-liquify-" .. g)
		end
	end
end
