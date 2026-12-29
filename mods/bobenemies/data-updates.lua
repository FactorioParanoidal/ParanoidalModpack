if settings.startup["bobmods-enemies-enableartifacts"].value == true then
  require("prototypes.artifact-loot")()
end

if data.raw.item["bob-resin"] then
  data.raw["simple-entity"]["bob-hardened-bile"].minable.results =
    { { type = "item", name = "bob-resin", amount_min = 10, amount_max = 16 } }
end

if mods["bobplates"] then
  bobmods.lib.recipe.replace_ingredient("bob-artifact-radar", "iron-gear-wheel", "bob-steel-gear-wheel")
end
if mods["bobtech"] then
  if data.raw.technology["bob-artifact-processing"] then
    bobmods.lib.tech.add_prerequisite("bob-alien-research", "bob-artifact-processing")
  end
end
if mods["bobwarfare"] then
  bobmods.lib.recipe.replace_ingredient("bob-artifact-radar", "radar", "bob-radar-2")
  bobmods.lib.tech.replace_prerequisite("bob-artifact-radar", "radar", "bob-radar-2")
  bobmods.lib.tech.remove_prerequisite("bob-artifact-radar", "military-2")
end

-- A weapon can have multiple source variants and a separate visual action.
-- Only the actual discharge area should filter electric units.
local function change_forms(weapon, apply)
  if not (weapon and weapon.ammo_type) then return end
  local forms = table.deepcopy(weapon.ammo_type)
  for _, form in ipairs(forms[1] and forms or {forms}) do apply(form) end
  weapon.ammo_type = forms
end
local discharge = data.raw["active-defense-equipment"]["discharge-defense-equipment"]
if discharge and discharge.attack_parameters then
  local attack = table.deepcopy(discharge.attack_parameters)
  change_forms(attack, function(form)
    local actions = form.action or {}
    for _, action in ipairs(actions.type and {actions} or actions) do
      if action.type == "area" then
        action.trigger_target_mask = {"not-electric-unit"}
        break
      end
    end
  end)
  discharge.attack_parameters = attack
end

if mods["combat-mechanics-overhaul"] then
  for _, mask in pairs({
    "ammo-turret",
    "artillery-turret",
    "capture-robot",
    "car",
    "character",
    "combat-robot",
    "construction-robot",
    "electric-turret",
    "fluid-turret",
    "gate",
    "logistic-robot",
    "turret",
    "unit",
    "unit-spawner",
    "wall",
  }) do
    local prototype_table = data.raw[mask]
    local mask_table = data.raw["utility-constants"].default.default_trigger_target_mask_by_type[mask]
    if prototype_table and mask_table then
      for _, prototype in pairs(prototype_table) do
        if not prototype.trigger_target_mask then
          prototype.trigger_target_mask = table.deepcopy(mask_table)
        end
      end
    end
  end
end

if bobmods.enemies.small_alien_artifacts ~= true then
  -- hide items
  for _, item_name in pairs({
    "bob-small-alien-artifact",
    "bob-small-alien-artifact-red",
    "bob-small-alien-artifact-orange",
    "bob-small-alien-artifact-yellow",
    "bob-small-alien-artifact-green",
    "bob-small-alien-artifact-blue",
    "bob-small-alien-artifact-purple",
  }) do
    if data.raw.item[item_name] then
      data.raw.item[item_name].hidden = true
    end
  end
  -- hide recipies
  for _, recipe_name in pairs({
    "bob-alien-artifact",
    "bob-alien-artifact-red-from-small",
    "bob-alien-artifact-orange-from-small",
    "bob-alien-artifact-yellow-from-small",
    "bob-alien-artifact-green-from-small",
    "bob-alien-artifact-blue-from-small",
    "bob-alien-artifact-purple-from-small",
  }) do
    if data.raw.recipe[recipe_name] then
      bobmods.lib.recipe.hide(recipe_name)
    end
  end
end

if mods["recycler"] then
  bobmods.lib.recipe.update_recycling_recipe_single("bob-artifact-radar", false)
end

local capture = mods["space-age"] and data.raw.ammo["capture-robot-rocket"]
if capture and capture.ammo_type then
  local targets = {}
  for _, spawner in pairs(data.raw["unit-spawner"] or {}) do
    if spawner.captured_spawner_entity then targets[#targets + 1] = spawner.name end
  end
  if #targets > 0 then
    table.sort(targets)
    capture.localised_description = {"item-description.capture-robot-rocket-alt"}
    change_forms(capture, function(form) form.target_filter = table.deepcopy(targets) end)
  end
end
