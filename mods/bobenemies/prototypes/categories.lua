data.raw["item-subgroup"].enemies.order = "b"
data:extend({
  {type = "item-subgroup", group = "enemies", name = "enemy-factions", order = "a"},
  {type = "item-subgroup", group = "intermediate-products", name = "bob-alien-artifact", order = "d"},
})
local function register(kind, names)
  for _, name in ipairs(names) do
    if not (data.raw[kind] and data.raw[kind][name]) then data:extend({{type = kind, name = name}}) end
  end
end
register("damage-type", {"bob-pierce", "bob-plasma"})
register("trigger-target-type", {"ground-structure", "electric-unit", "not-electric-unit", "not-fire-unit"})

-- Several kinds may share a default mask. Build an independent list before
-- adding immunity tags; keep the explicit structure and spider profiles.
local defaults = data.raw["utility-constants"].default.default_trigger_target_mask_by_type
local function extend(kind, ...)
  local mask, present = {}, {}
  for _, tag in ipairs(defaults[kind] or {"common"}) do
    if not present[tag] then mask[#mask + 1], present[tag] = tag, true end
  end
  for _, tag in ipairs({...}) do
    if not present[tag] then mask[#mask + 1], present[tag] = tag, true end
  end
  defaults[kind] = mask
end
for _, kind in ipairs({"turret", "ammo-turret", "electric-turret", "fluid-turret", "artillery-turret", "unit-spawner", "wall", "gate"}) do
  defaults[kind] = {"common", "ground-structure", "not-fire-unit"}
end
for _, kind in ipairs({"capture-robot", "car", "character", "combat-robot", "construction-robot", "logistic-robot"}) do
  extend(kind, "not-electric-unit", "not-fire-unit")
end
extend("unit", "not-fire-unit", "not-electric-unit")
defaults["spider-vehicle"] = {"common", "ground-unit", "not-electric-unit", "not-fire-unit"}
