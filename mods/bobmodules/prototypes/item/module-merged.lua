local catalog = require("prototypes.recipe.families")
if not catalog.merged[1] then return end
local sounds = require("__base__.prototypes.item_sounds")

-- Combine only the beneficial effects of the tier-five ingredients, never
-- their penalties. Each variant owns an independent table for late writers.
local function fifth(key)
  return data.raw.module[catalog.by_key[key].modules[5]].effect
end
local variants = {"base", "productivity", "quality"}
local modules = {}
for index, name in ipairs(catalog.merged) do
  local variant = variants[index]
  local effect = {
    speed = fifth("speed").speed,
    pollution = fifth("pollution-clean").pollution,
    consumption = fifth("efficiency").consumption,
  }
  if variant ~= "base" then effect[variant] = fifth(variant)[variant] end
  modules[index] = {
    type = "module", name = name, tier = 1, subgroup = "god-module", category = "god", order = "m-x-" .. index,
    icon = "__bobmodules__/graphics/icons/god-module/" .. name:sub(5) .. ".png", icon_size = 64,
    inventory_move_sound = sounds.module_inventory_move, pick_sound = sounds.module_inventory_pickup,
    drop_sound = sounds.module_inventory_move, stack_size = 50, weight = 200000,
    effect = effect, art_style = "bob-god-" .. variant, requires_beacon_alt_mode = false,
  }
end
data:extend(modules)
