-- Restore the actual crane unlocks after configuration changes. Other
-- mods can add recipes to our technologies and alternative unlocks to ours.
local M = {}

function M.reload_tech_unlock(names)
  local filters, owners = {}, {}
  for _, name in ipairs(names) do
    local prototype = prototypes.recipe[name]
    if prototype then
      filters[#filters + 1] = {filter = "unlocks-recipe", recipe = name}
      owners[name] = {enabled = prototype.enabled}
    end
  end
  if not filters[1] then return end
  for tech_name, tech in pairs(prototypes.get_technology_filtered(filters)) do
    local ours = tech_name:find("^technology%-.+%-crane$")
    for _, effect in pairs(tech.effects) do
      if effect.type == "unlock-recipe" then
        local list = owners[effect.recipe]
        if list then
          list[#list + 1] = tech_name
          if ours then list.ours = true end
        end
      end
    end
  end
  for _, force in pairs(game.forces) do
    local techs, recipes = force.technologies, force.recipes
    for name, list in pairs(owners) do
      local recipe = list.ours and recipes[name]
      if recipe then
        local unlocked = list.enabled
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
