-- Derive a positive vegetation list without importing Alien Biomes code or assuming every tree is live.
local C = require("field.shared")
local list = {}
for _, prototype in pairs(data.raw.tree or {}) do
  local localized = prototype.localised_name
  local own_alien_tree = type(localized) == "table" and localized[1] == "alien-biomes.ab-tree"
  local base_tree = prototype.name:match("^tree%-0[1-9]$") or prototype.name:match("^tree%-0[1-9]%-red$")
    or prototype.name:match("^tree%-0[1-9]%-brown$")
  if (base_tree or own_alien_tree) and (prototype.max_health or 0) > 0 then
    list[#list + 1] = prototype.name
  end
end
table.sort(list)
data:extend({{type = "mod-data", name = C.tree_registry, data_type = C.tree_registry, data = {trees = list}}})
