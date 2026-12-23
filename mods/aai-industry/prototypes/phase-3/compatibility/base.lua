-- The bulk craft simulation needs the early unlocks, not an unrestricted
-- force. Only extend a Lua initializer; leave other simulation formats alone.
local tips = data.raw["tips-and-tricks-item"]
local entry = tips and tips["bulk-crafting"]
local simulation = entry and entry.simulation
if simulation and type(simulation.init) == "string" then
  local modified = table.deepcopy(simulation)
  modified.init = [[do
    local tech = game.forces.player.technologies
    for _, name in ipairs({"basic-logistics", "burner-mechanics"}) do
      if tech[name] then tech[name].researched = true end
    end
  end
  ]] .. simulation.init
  entry.simulation = modified
end

-- Ship properties must not leak into containers copied from this prototype.
local ship = data.raw.container["crash-site-spaceship"]
if ship then
  local flags, present = {}, {}
  for _, flag in ipairs(ship.flags or {}) do
    flags[#flags + 1], present[flag] = flag, true
  end
  for _, flag in ipairs({"no-automated-item-removal", "no-automated-item-insertion"}) do
    if not present[flag] then flags[#flags + 1] = flag end
  end
  ship.flags = flags
end
