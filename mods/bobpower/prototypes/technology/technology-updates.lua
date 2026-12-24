-- Battery gates are added with the corresponding material substitutions.
local tech = bobmods.lib.tech
local research = data.raw.technology

if settings.startup["bobmods-power-poles"].value == true then
  if bobmods.tech and bobmods.tech.advanced_logistic_science then
    local function add_pack(name, pack, gate)
      local parent, owner = research[pack], research[name]
      if not (parent and parent.enabled ~= false and owner and owner.unit and bobmods.lib.item.exists("item", pack)) then return end
      if tech.add_new_science_pack(name, pack, 1) and gate then tech.add_prerequisite(name, pack) end
    end
    add_pack("bob-electric-pole-2", "chemical-science-pack", true)
    for _, family in ipairs({"bob-electric-pole-", "bob-electric-substation-"}) do
      for tier = 3, 4 do add_pack(family .. tier, "bob-advanced-logistic-science-pack", tier == 3) end
    end
  end

  bobmods.lib.tech.set_science_pack_count("electric-energy-distribution-1", 100)
  bobmods.lib.tech.set_science_pack_count("electric-energy-distribution-2", 250)
end

if settings.startup["bobmods-power-solar"].value then
  local family = {"bob-solar-panel-small", "solar-panel", "bob-solar-panel-large"}
  local solar = research["solar-energy"]
  if solar and tech.add_recipe_unlocks(solar.name, family, true) then
    -- Keep unlock metadata and the relative order of unrelated effects.
    local panels, effects = {}, {}
    for _, name in ipairs(family) do panels[name] = true end
    for _, effect in ipairs(solar.effects) do
      local name = effect.type == "unlock-recipe" and effect.recipe
      if not panels[name] then effects[#effects + 1] = effect
      elseif panels[name] == true then panels[name] = effect end
    end
    for _, name in ipairs(family) do effects[#effects + 1] = panels[name] end
    solar.effects = effects
  end
end

if settings.startup["bobmods-power-accumulators"].value then
  tech.add_recipe_unlocks("electric-energy-accumulators", {"bob-fast-accumulator", "bob-slow-accumulator"})
end

if settings.startup["bobmods-power-steam"].value == true then
  local basic, logistic = research["basic-fluid-handling"], research["logistic-science-pack"]
  if mods["aai-industry"] and research["steam-power"] and basic and not basic.hidden and basic.enabled ~= false
      and logistic and not logistic.hidden and logistic.enabled ~= false then
    tech.add_prerequisite("steam-power", "basic-fluid-handling")
    tech.add_prerequisite("steam-power", "logistic-science-pack")
    tech.remove_prerequisite("steam-power", "fluid-handling")
  end
end
