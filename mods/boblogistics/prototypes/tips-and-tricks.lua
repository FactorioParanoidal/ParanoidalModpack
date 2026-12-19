-- Adapt the live Base scripts rather than carrying copies of the old quickbar,
-- recipe and logistics widget APIs. Preserve other mods' setup and view settings.
local tips = data.raw["tips-and-tricks-item"]
local function adapt(name, transform)
  local tip = tips[name]
  local simulation = tip and tip.simulation
  if simulation and type(simulation.init) == "string" then
    simulation.init = transform(simulation.init)
  end
end

adapt("e-confirm", function(init)
  return init:gsub('slot_data = "transport%-belt"', 'slot_data = "steel-chest"')
             :gsub('slot_data = "storage%-chest"', 'slot_data = "pipe"')
end)

local logistics = "game.forces.player.technologies.logistics.researched = true\n"
adapt("pipette", function(init) return logistics .. init end)
adapt("bulk-crafting", function(init)
  -- Base supplies 200 plates and gears in two stacks each.
  return logistics .. init:gsub('recipe = "transport%-belt"', 'recipe = "burner-inserter"', 1)
end)
