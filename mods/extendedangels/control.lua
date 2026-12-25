-- Only reconcile recipes that this mod previously touched. The final owner can
-- differ from the one in data-updates (notably the puffer and farm branches).
local function unlock_index()
  local owners, filters = {}, {}
  local function track(name, restore_only)
    local prototype = prototypes.recipe[name]
    if not prototype or prototype.hidden then return end
    owners[name] = { default = prototype.enabled, restore_only = restore_only }
    filters[#filters + 1] = { filter = "unlocks-recipe", recipe = name }
  end

  for _, name in ipairs({
    "angels-washing-plant-3", "angels-advanced-chemical-plant-3",
    "angels-powder-zinc", "angels-gas-argon", "angels-hydro-plant-4",
    "angels-salination-plant-3", "angels-ore-crusher-4", "angels-ore-floatation-cell-4",
  }) do track(name) end

  -- A missing research must not revoke a scripted grant in the additive branches.
  for _, name in ipairs({
    "angels-solid-tungsten-trioxide-smelting", "angels-pellet-tungsten-smelting-2",
    "angels-solid-sodium-tungstate-smelting", "angels-casting-powder-tungsten-3",
  }) do track(name, true) end
  if script.active_mods["paranoidal-clowns"] then
    track("angels-solid-disodium-phosphate", true)
    track("angels-solid-tetrasodium-pyrophosphate", true)
  end
  if script.active_mods["angelsbioprocessing"] then
    for _, name in ipairs({
      "angels-bio-generator-temperate", "angels-bio-generator-swamp", "angels-bio-generator-desert",
      "angels-bio-arboretum", "angels-bio-refugium-puffer", "angels-bio-refugium-biter", "angels-bio-press",
    }) do
      track(name .. "-2", true)
      track(name .. "-3", true)
    end
    track("angels-bio-butchery-2", true)
    track("angels-crop-farm-2", true)
    track("angels-composter-2", true)
    track("angels-bio-processor-2", true)
  end

  if filters[1] then
    for tech_name, technology in pairs(prototypes.get_technology_filtered(filters)) do
      for _, effect in pairs(technology.effects) do
        if effect.type == "unlock-recipe" then
          local list = owners[effect.recipe]
          if list then list[#list + 1] = tech_name end
        end
      end
    end
  end
  return owners
end

script.on_configuration_changed(function()
  local owners = unlock_index()
  for _, force in pairs(game.forces) do
    local technologies = force.technologies
    local recipes = force.recipes
    for name, list in pairs(owners) do
      local recipe = recipes[name]
      if recipe and list[1] then
        local enabled = list.default
        for i = 1, #list do
          local technology = technologies[list[i]]
          if technology and technology.researched then enabled = true; break end
        end
        if (enabled or not list.restore_only) and recipe.enabled ~= enabled then
          recipe.enabled = enabled
        end
      end
    end

    -- Kept separate: Paranoidal applies its own nitrogen override after this handler.
    recipes["angels-air-filter-4"].enabled = technologies["angels-advanced-chemistry-4"].researched
  end
end)
