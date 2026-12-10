game.reload_script()

-- Old bricks and scenario grids shared tutorial-grid. Their origin cannot be
-- recovered from a tile name or its hidden tile, so leave the tiles intact.

-- Fix tech tree changes

local changed_tech = {
  "angels-steel-smelting-2",
  "angels-steel-smelting-3",
}

for index, force in pairs(game.forces) do
  force.reset_recipes()
  force.reset_technologies()
  force.reset_technology_effects()

  for _, tech_name in pairs(changed_tech) do
    local tech = force.technologies[tech_name]
    if tech and tech.enabled ~= tech.prototype.enabled then
      tech.enabled = tech.prototype.enabled
    end
  end
end
