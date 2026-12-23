-- Krastorio2 fixes
if mods["Krastorio2"] then
  data.raw.pump.pump.fast_replaceable_group = "pipe"
  if
    settings.startup["bobmods-logistics-inserteroverhaul"].value == true and data.raw.inserter["long-handed-inserter"]
  then
    data.raw.inserter["long-handed-inserter"].fast_replaceable_group = "inserter"
  end
end

if mods["aai-industry"] and settings.startup["bobmods-logistics-beltoverhaul"].value then
  local function belt_tier_available()
    for _, name in ipairs({"transport-belt", "underground-belt", "splitter"}) do
      local basic = "bob-basic-" .. name
      if not (data.raw.recipe[name] and data.raw.item[basic] and data.raw.recipe[basic]) then return false end
    end
    return data.raw.item.motor ~= nil
  end
  if data.raw.technology["logistics-0"] and data.raw.technology.logistics and belt_tier_available() then
    data.raw.technology["logistics-0"].localised_name = { "", { "technology-name.logistics" }, " 0" }
    if data.raw.technology["basic-logistics"] then
      bobmods.lib.tech.transfer_recipe_unlocks("basic-logistics", "logistics", {"transport-belt"})
      bobmods.lib.tech.remove_prerequisite("basic-logistics", "burner-mechanics")
    end
    bobmods.lib.tech.add_recipe_unlock("logistics", "transport-belt")
    bobmods.lib.tech.remove_prerequisite("logistics-0", "basic-logistics")
    bobmods.lib.tech.add_prerequisite("logistics-0", "burner-mechanics")
    bobmods.lib.tech.add_recipe_unlock("logistics-0", "copper-cable")
    bobmods.lib.tech.remove_prerequisite("logistics", "basic-logistics")
    local metal = mods.bobplates and data.raw.item["bob-tin-plate"] and "bob-tin-plate" or "iron-plate"
    local function upgrade(name, plates, motors)
      data.raw.recipe[name].ingredients = {
        {type = "item", name = "bob-basic-" .. name, amount = 1},
        {type = "item", name = metal, amount = plates},
        {type = "item", name = "motor", amount = motors},
      }
      if mods.recycler then bobmods.lib.recipe.update_recycling_recipe_single(name) end
    end
    upgrade("transport-belt", 2, 2)
    upgrade("underground-belt", 14, 20)
    upgrade("splitter", 8, 4)
  end
end

local turbo, logistics = data.raw.technology["turbo-transport-belt"], data.raw.technology["logistics-4"]
if mods["space-age"] and turbo and logistics then
  bobmods.lib.tech.global_replace_prerequisite(turbo.name, logistics.name)
  local effects = table.deepcopy(logistics.effects or {})
  local unlocked = {}
  for _, effect in ipairs(effects) do
    if effect.type == "unlock-recipe" then unlocked[effect.recipe] = true end
  end
  for _, effect in ipairs(turbo.effects or {}) do
    if effect.type ~= "unlock-recipe" or not unlocked[effect.recipe] then
      effects[#effects + 1] = table.deepcopy(effect)
      if effect.type == "unlock-recipe" then unlocked[effect.recipe] = true end
    end
  end
  logistics.effects, turbo.effects = effects, {}
  bobmods.lib.tech.hide(turbo.name)
end
