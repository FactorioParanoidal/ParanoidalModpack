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

local function restrict(force, prior)
  for _, name in ipairs(combat) do
    local technology = force.technologies[name]
    if technology then
      if prior and not technology.enabled then prior[name] = true end
      if technology.enabled then technology.enabled = false end
    end
  end
end

script.on_init(function()
  -- New forces inherit the data-stage policy, not another force's overrides.
  storage.non_combat = non_combat()
end)

script.on_configuration_changed(function()
  local disabled = non_combat()
  local previous = storage.non_combat
  if previous == disabled then
    -- New variants and third-party technology resets can arrive without a
    -- mode transition. Do not recapture our own locks as external ones.
    if disabled then
      for _, force in pairs(game.forces) do restrict(force) end
    end
    return
  end
  storage.non_combat = disabled

  -- A legacy save without a mode marker is not evidence that a disabled
  -- technology belonged to this mod. Never re-enable it on that first load.
  if previous == nil and not disabled then return end
  local locked = storage.locked_before_non_combat or {}
  for _, force in pairs(game.forces) do
    local prior = locked[force.index] or {}
    if disabled then
      -- Unknown legacy ownership is not permission to lift an existing lock
      -- during a later transition either.
      restrict(force, prior)
      if next(prior) then locked[force.index] = prior end
    else
      for _, name in ipairs(combat) do
        local tech = force.technologies[name]
        if tech and not tech.enabled and not prior[name] and tech.prototype.enabled and not tech.prototype.hidden then
          tech.enabled = true
        end
      end
    end
  end
  storage.locked_before_non_combat = disabled and locked or nil
end)

script.on_event(defines.events.on_force_reset, function(event)
  if storage.non_combat then restrict(event.force) end
end)

script.on_event(defines.events.on_forces_merged, function(event)
  local locked = storage.locked_before_non_combat
  if locked then locked[event.source_index] = nil end
  -- A merge can bring over an enabled technology. Keep the destination's
  -- own prior restrictions; never import the removed force's exceptions.
  if storage.non_combat and event.destination.valid then restrict(event.destination) end
end)
