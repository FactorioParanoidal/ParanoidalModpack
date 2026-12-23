-- Restore the actual crane unlocks after configuration changes. Other
-- mods can add recipes to our technologies and alternative unlocks to ours.
local M = {}

function M.reload_tech_unlock(names)
  local filters, owners = {}, {}
  for _, name in ipairs(names) do
    if prototypes.recipe[name] then
      filters[#filters + 1] = {filter = "unlocks-recipe", recipe = name}
      owners[name] = {}
    end
  end
  if not filters[1] then return end
  for tech_name, tech in pairs(prototypes.get_technology_filtered(filters)) do
    for _, effect in pairs(tech.effects) do
      if effect.type == "unlock-recipe" then
        local list = owners[effect.recipe]
        if list then
          list[#list + 1] = tech_name
          if tech_name:match("^technology%-.+%-crane$") then list.ours = true end
        end
      end
    end
  end
  for _, force in pairs(game.forces) do
    local techs, recipes = force.technologies, force.recipes
    for name, list in pairs(owners) do
      local recipe = recipes[name]
      if list.ours and recipe then
        local unlocked = prototypes.recipe[name].enabled
        for i = 1, #list do
          local tech = techs[list[i]]
          if tech and tech.researched then unlocked = true; break end
        end
        if recipe.enabled ~= unlocked then recipe.enabled = unlocked end
      end
    end
  end
end

return M
