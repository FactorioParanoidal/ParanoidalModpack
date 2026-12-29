-- Processing recipes only. Keep the existing registration batches and give
-- each recipe its own rows and categories for later Angel and Bob overrides.
local parts = {}

function parts.item(name, amount) return {type = "item", name = name, amount = amount} end
function parts.fluid(name, amount) return {type = "fluid", name = name, amount = amount} end

function parts.recipe(name, category, subgroup, seconds, order, fields)
  fields.type, fields.name, fields.enabled = "recipe", name, false
  fields.categories, fields.subgroup = {category}, subgroup
  fields.energy_required, fields.order = seconds, order
  return fields
end

return parts
