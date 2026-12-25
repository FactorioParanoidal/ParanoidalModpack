if not (mods["angelsaddons-storage"] and angelsmods.addons.storage.warehouses) then return end

local families = require("prototypes.warehouse-families")
local function item(name, amount) return { type = "item", name = name, amount = amount } end
local standard = {
  { item("iron-plate", 500), item("stone-brick", 100) },
  { item("angels-plate-aluminium", 400) },
  { item("angels-plate-titanium", 800) },
  { item("angels-plate-tungsten", 1000) },
}
if mods["bobplates"] then
  standard[2] = { item("bob-invar-alloy", 400), item("bob-brass-gear-wheel", 150), item("bob-steel-bearing", 100) }
  standard[3] = { item("bob-titanium-plate", 800), item("bob-titanium-bearing", 200) }
  standard[4] = { item("tungsten-plate", 1000), item("bob-nitinol-bearing", 250) }
end
local logistic = table.deepcopy(standard)
logistic[1] = { item("steel-plate", 250), item("electronic-circuit", 100), item("advanced-circuit", 40) }
logistic[3][#logistic[3] + 1] = item("processing-unit", 200)
logistic[4][#logistic[4] + 1] = item(mods["bobplates"] and "bob-advanced-processing-unit" or "processing-unit", 200)

local previous_required = settings.startup["extangels-warehouses-require-previous"].value
local patches = {}
for _, family in ipairs(families) do
  local base = data.raw.recipe[family.name]
  local costs = family.logistic and logistic or standard
  if base then
    for tier, name in ipairs(family.names) do
      if data.raw.item[name] then
        local recipe = tier == 1 and base or table.deepcopy(base)
        recipe.ingredients = table.deepcopy(costs[tier])
        recipe.energy_required = 20
        if tier > 1 then
          -- A deep merge of array fields can leak a base by-product, its amount
          -- or its main_product into an unrelated tier. Replace the whole result.
          recipe.name, recipe.enabled = name, false
          recipe.results = { item(name, 1) }
          recipe.main_product = name
          recipe.subgroup = "angels-warehouses-" .. tier
          recipe.icon, recipe.icons, recipe.icon_size = nil, nil, nil
          recipe.localised_name, recipe.localised_description = nil, nil
          data:extend({ recipe })
        end
        local prior = family.names[tier - 1]
        if tier == 1 and family.logistic then prior = "angels-warehouse" end
        if previous_required and prior then
          patches[#patches + 1] = { name = name, ingredients = { item(prior, 1) } }
        end
      end
    end
  end
end
-- Preserve Angel's deferred ordering with respect to other recipe overrides.
if patches[1] then angelsmods.functions.OV.patch_recipes(patches) end
