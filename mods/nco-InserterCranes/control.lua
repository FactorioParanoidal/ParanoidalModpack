local unlocks = require("script.reload-tech-unlock")
local cranes = require("cranes")

-- The current Bob grid knows the crane footprint. Only entries in old saves
-- can still need removal; a fresh force does not need a research reset.
script.on_configuration_changed(function()
  local names = {}
  for _, pair in ipairs(cranes) do
    for i = 2, 3 do
      local name = pair[i]
      if prototypes.entity[name] then names[#names + 1] = name end
    end
  end
  unlocks.reload_tech_unlock(names)
  local api = remote.interfaces.bobinserters
  if api and api.unblacklist_inserters and names[1] then
    remote.call("bobinserters", "unblacklist_inserters", names)
  end
end)
