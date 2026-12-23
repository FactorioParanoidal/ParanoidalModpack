local startup = settings.startup
if not (bobmods.plates and startup["bobmods-revamp-rtg"].value and startup["bobmods-revamp-hardmode"].value) then return end
local raw, api = data.raw, bobmods.lib.recipe
local cobaltate = raw.recipe["bob-sodium-cobaltate"]
if cobaltate and raw.fluid["bob-carbon-dioxide"] then
  cobaltate.emissions_multiplier = 0.2
  require("prototypes.routes").add_byproduct(cobaltate, {type = "fluid", name = "bob-carbon-dioxide", amount = 150})
end

if raw.fluid["bob-pure-water"] then
  local carbonate = raw.recipe["bob-sodium-carbonate"]
  if carbonate then
    -- Preserve the water outlet (first fluid box) and CO2 outlet. Do not
    -- remove water by name and append an unconditional ten-unit product.
    local results
    for i, row in ipairs(carbonate.results or {}) do
      if row.type == "fluid" and row.name == "water" then
        results = results or table.deepcopy(carbonate.results)
        local replacement = results[i]
        replacement.name = "bob-pure-water"
        if row.amount and row.ignored_by_productivity == nil then replacement.ignored_by_productivity = row.amount end
      end
    end
    if results then
      carbonate.results = results
      if carbonate.main_product == "water" then carbonate.main_product = "bob-pure-water" end
    end
  end
  if raw.recipe["bob-ammonium-chloride-reprocessing"] then
    api.replace_product("bob-ammonium-chloride-reprocessing", "fluid", "water", "bob-pure-water")
  end
  if raw.recipe["bob-brine"] then api.replace_ingredient("bob-brine", "water", "bob-pure-water", "fluid") end
end
bobmods.lib.tech.add_recipe_unlocks("bob-rtg", {"bob-brine-electrolysis", "bob-brine", "bob-ammoniated-brine",
  "bob-sodium-bicarbonate", "bob-ammonium-chloride-reprocessing"})
