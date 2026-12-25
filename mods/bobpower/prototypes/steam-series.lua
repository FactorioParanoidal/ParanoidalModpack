-- The index within each family is not its position on the steam ladder.
-- In particular, the first liquid boiler is the counterpart of solid tier 2.
local M = {
  temperatures = {165, 315, 465, 615, 765},
  boilers = {"boiler", "bob-boiler-2", "bob-boiler-3", "bob-boiler-4", "bob-boiler-5"},
  oil = {"bob-oil-boiler", "bob-oil-boiler-2", "bob-oil-boiler-3", "bob-oil-boiler-4"},
  exchangers = {"heat-exchanger", "bob-heat-exchanger-2", "bob-heat-exchanger-3", "bob-heat-exchanger-4"},
  engines = {"steam-engine", "bob-steam-engine-2", "bob-steam-engine-3", "bob-steam-engine-4", "bob-steam-engine-5"},
  turbines = {"steam-turbine", "bob-steam-turbine-2", "bob-steam-turbine-3"},
}

-- Always copy the same donor, never the previous tier. Keep the donor's
-- fluid ports, circuit connectors and graphics, not its upgrade destination.
function M.machines(base, names, offset, configure)
  local entities = {}
  local first = names[1] == base.name and 2 or 1
  for tier = first, #names do
    local entity = table.deepcopy(base)
    entity.name, entity.next_upgrade = names[tier], names[tier + 1]
    entity.minable = {result = entity.name, mining_time = base.type == "generator" and 1 or 0.5}
    entity.icons = nil
    local temperature = M.temperatures[tier + offset]
    if base.type == "generator" then entity.maximum_temperature = temperature
    else entity.target_temperature = temperature end
    configure(entity, tier)
    entities[#entities + 1] = entity
  end
  if first == 2 then base.next_upgrade = names[2] end
  data:extend(entities)
end

function M.generators(names, offset, health)
  local base = data.raw.generator[names[1]]
  M.machines(base, names, offset, function(entity, tier)
    entity.icon = "__base__/graphics/icons/" .. base.name .. ".png"
    entity.icon_size, entity.max_health = 64, health[tier]
    entity.localised_description = {"entity-description." .. base.name}
  end)
end

return M
