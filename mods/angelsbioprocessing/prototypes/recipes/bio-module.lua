local recipes = {}
local function item(name, amount) return {type = "item", name = name, amount = amount} end
for i, row in ipairs(require("prototypes.yield-tiers").tiers) do
  local inputs = {}
  if row.previous then inputs[1] = item(row.previous, row.bob and 1 or i + 2) end
  if row.bob then
    inputs[#inputs + 1] = item(row.productivity_module, 1)
    inputs[#inputs + 1] = item(row.partner, 1)
  else
    inputs[#inputs + 1] = item(row.crystal, 1)
    inputs[#inputs + 1] = item("advanced-circuit", 5)
    inputs[#inputs + 1] = item(i == 1 and "electronic-circuit" or "processing-unit", 5)
  end
  inputs[#inputs + 1] = item("angels-token-bio", row.bob and 1 or i)
  recipes[i] = {
    type = "recipe", name = row.name, enabled = false, energy_required = row.time,
    localised_name = not row.bob and {"item-name." .. row.name} or nil,
    ingredients = inputs, results = {item(row.name, 1)},
  }
end
data:extend(recipes)
