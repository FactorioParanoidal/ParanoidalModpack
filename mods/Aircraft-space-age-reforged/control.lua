local aircraft = require("shared.aircraft")
local combat = {}
for _, spec in ipairs(aircraft.aircraft) do
  if spec.name ~= "cargo-plane" then
    combat[#combat + 1] = spec.technology
    combat[#combat + 1] = spec.technology .. "-carbon-fiber"
  end
end

local function non_combat()
  return settings.startup["non-combat-mode"].value
end

script.on_init(function()
  -- New forces inherit the data-stage policy, not another force's overrides.
  storage.non_combat = non_combat()
end)

script.on_configuration_changed(function()
  local disabled = non_combat()
  local previous = storage.non_combat
  if previous == disabled then return end
  storage.non_combat = disabled

  -- A legacy save without a mode marker is not evidence that a disabled
  -- technology belonged to this mod. Never re-enable it on that first load.
  if previous == nil and not disabled then return end
  local locked = storage.locked_before_non_combat or {}
  for _, force in pairs(game.forces) do
    local prior = locked[force.index] or {}
    for _, name in ipairs(combat) do
      local tech = force.technologies[name]
      if tech then
        if disabled then
          if previous == false and not tech.enabled then prior[name] = true end
          tech.enabled = false
        elseif not prior[name] and tech.prototype.enabled and not tech.prototype.hidden then
          tech.enabled = true
        end
      end
    end
    if next(prior) then locked[force.index] = prior end
  end
  storage.locked_before_non_combat = disabled and locked or nil
end)

script.on_event(defines.events.on_forces_merged, function(event)
  local locked = storage.locked_before_non_combat
  if locked then locked[event.source_index] = nil end
end)
