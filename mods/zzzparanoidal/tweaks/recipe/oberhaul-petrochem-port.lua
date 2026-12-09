-- Порт Oberhaul prototypes/petrochemchange.lua (1.1, в 2.0 не портирован). Значения — дамп 1.1; имена → 2.0 (angels-*).
require("__zzzparanoidal__.paralib")

-- новые рецепты: карбон через CO2 + альтернативный NO
data:extend({
  {
    type = "recipe",
    name = "angels-coke-purification-3",
    categories = {"angels-liquifying"},
    subgroup = "angels-petrochem-coal",
    energy_required = 2,
    enabled = false,
    localised_name = { "item-name.angels-solid-carbon" },
    ingredients = {
      { type = "item", name = "angels-solid-coke", amount = 2 },
      { type = "fluid", name = "angels-gas-carbon-dioxide", amount = 40 },
    },
    results = { { type = "item", name = "angels-solid-carbon", amount = 3 } },
    order = "d[coke-purification]-c",
  },
  {
    type = "recipe",
    name = "angels-gas-nitrogen-monoxide-2",
    categories = {"chemistry"},
    subgroup = "angels-petrochem-nitrogen",
    energy_required = 2,
    enabled = false,
    localised_name = { "fluid-name.angels-gas-nitrogen-monoxide" },
    ingredients = {
      { type = "fluid", name = "angels-gas-ammonia", amount = 60 },
      { type = "fluid", name = "angels-gas-oxygen", amount = 40 },
    },
    results = { { type = "fluid", name = "angels-gas-nitrogen-monoxide", amount = 10 } },
    order = "c[gas-nitrogen-dioxide]-2",
  },
})

-- coke-purification-3 открывается углём III, как в финале 1.1.
-- NO-2 остаётся неоткрываемым: строка enabled="false" в Beta 8 дала настоящий false
-- и у прототипа, и у force в проверке 1.1.107. Старую странность не улучшаем.
paralib.bobmods.lib.tech.add_recipe_unlock("angels-coal-processing-3", "angels-coke-purification-3")

-- rubber: 40 resin
local rubber = data.raw.recipe["bob-rubber"]
if rubber then
  rubber.energy_required = 12
  rubber.ingredients = { { type = "item", name = "resin", amount = 40 } }
end
