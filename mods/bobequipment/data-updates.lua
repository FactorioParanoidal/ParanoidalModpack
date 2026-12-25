require("prototypes.recipe.updates")
require("prototypes.technology.technology-updates")
require("prototypes.armor-updates")

if mods.recycler then
  local p = require("prototypes.personal-parts")
  local recycle = bobmods.lib.recipe.update_recycling_recipe_single
  for _, family in ipairs({p.shield, p.battery, p.reactor, p.night, p.solar, p.laser, p.legs,
      p.port, p.antenna, p.chargepad, p.robot, p.armor}) do
    for tier, name in ipairs(family) do
      -- Base owns the first shield; solar IV keeps its dedicated reverse icon.
      if family ~= p.shield or tier > 1 then recycle(name, name ~= p.solar[4]) end
    end
  end
end
