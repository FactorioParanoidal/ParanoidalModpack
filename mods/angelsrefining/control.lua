local starting_items = require("src.starting_items")
local ground_water_pump = require("src.ground_water_pump")
local sea_pump = require("src.sea-pump")

local removal_events = {
  defines.events.on_entity_died, defines.events.on_player_mined_entity,
  defines.events.on_robot_mined_entity, defines.events.script_raised_destroy,
}

-- Removal only inspects the worker; a shell or its ghost has no deposit to retire.
local function refresh_pump_filters()
  local data = storage.SP_data
  local worker = data and data.prototype_data and data.prototype_data.sea_pump_name
  local removal_filter = worker and {{ filter = "name", name = worker }} or nil
  for _, event in ipairs(removal_events) do
    script.set_event_filter(event, removal_filter)
  end
  if not worker then return end
  -- The shell raises a build for its worker. Do not send unrelated ore builds to this handler.
  local placeable = data.prototype_data.sea_pump_placeable
  if placeable and prototypes.entity[placeable] then
    local filter = { { filter = "name", name = placeable }, { filter = "ghost_name", name = placeable, mode = "or" },
      { filter = "ghost_name", name = worker, mode = "or" } }
    for _, event in ipairs({ defines.events.on_built_entity, defines.events.on_robot_built_entity,
      defines.events.script_raised_revive }) do
      script.set_event_filter(event, filter)
    end
    script.set_event_filter(defines.events.script_raised_built, {
      filter[1], filter[2], filter[3], { filter = "name", name = worker, mode = "or" },
    })
  end
end

-- initialisation
local on_configuration_changed = require("src.mod-config")
script.on_configuration_changed(function(event)
  on_configuration_changed(event)
  refresh_pump_filters()
end)
script.on_init(function()
  starting_items:on_init()
  sea_pump:on_init()
  refresh_pump_filters()
end)
script.on_load(refresh_pump_filters)

-- on_build_entity only reads the event tag map. Ghost tags live on the ghost.
local no_tags = {}
local function on_built(event)
  sea_pump:on_build_entity(event.entity, event.tags or no_tags)
end
script.on_event(defines.events.on_built_entity, on_built)
script.on_event(defines.events.on_robot_built_entity, on_built)
script.on_event(defines.events.script_raised_built, function(event)
  sea_pump:on_build_entity(event.entity, no_tags)
end)
script.on_event(defines.events.script_raised_revive, on_built)
script.on_event(defines.events.on_post_entity_died, function(event)
  if event.ghost then sea_pump:on_build_entity(event.ghost, no_tags) end
end)

script.on_event(defines.events.on_player_rotated_entity, function(event)
  ground_water_pump:on_player_rotated_entity(event.entity, event.previous_direction, event.player_index)
end)

-- destroy events
local function on_removed(event)
  sea_pump:on_remove_entity(event.entity)
end
for _, event in ipairs(removal_events) do
  script.on_event(event, on_removed)
end

script.on_event(defines.events.on_object_destroyed, function(event) sea_pump:on_object_destroyed(event) end)

-- blueprint events
local function on_blueprint(event)
  sea_pump:on_blueprint_setup(event.player_index)
end
script.on_event(defines.events.on_player_setup_blueprint, on_blueprint)
script.on_event(defines.events.on_player_configured_blueprint, on_blueprint)
