if not data.raw.item["bob-glass"] then return end

local AF = angelsmods.functions
local function glass(polymer, amount, order)
  local name = polymer .. "-glass"
  return {
    type = "recipe", name = name, categories = {"chemistry"},
    subgroup = "angels-petrochem-solids", energy_required = 2, enabled = false,
    ingredients = {{type = "item", name = "solid-" .. polymer, amount = 1}},
    results = {{type = "item", name = "bob-glass", amount = amount}},
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-molten-glass"),
    order = "c[glass]-" .. order .. "[" .. name .. "]",
  }
end

data:extend({glass("pmma", 10, "b"), glass("pc", 2, "a")})
for _, polymer in ipairs({"pc", "pmma"}) do
  local recipe = polymer .. "-glass"
  AF.allow_productivity(recipe)
  AF.OV.add_unlock("plastic-" .. polymer, recipe)
end
