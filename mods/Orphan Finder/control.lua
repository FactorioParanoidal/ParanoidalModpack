-- Create marker around provided entity and store reference to marker in storage.arrows[player_index][entity.unit_number]
function create_arrow(entity, player_index)
  storage.arrows = storage.arrows or {}
  storage.arrows[player_index] = storage.arrows[player_index] or {}
  storage.arrows[player_index][entity.unit_number] = entity.surface.create_entity{
    name = "orphan-arrow",
    position = entity.position
  }
end

local function has_markers()
  return storage.arrows and next(storage.arrows) ~= nil
end

-- Remove markers for this target from every owner's set.
function delete_arrow(entity)
  if not has_markers() then return false end
  local found = false
  local unit_number = entity.unit_number
  for owner, arrows in pairs(storage.arrows) do
    local arrow = arrows[unit_number]
    if arrow then
      if arrow.valid then arrow.destroy() end
      arrows[unit_number] = nil
      if not next(arrows) then storage.arrows[owner] = nil end
      found = true
    end
  end
  return found
end

-- Remove all markers belonging to provided player and return true if any were removed
function clear_arrows(player_index)
  local arrows = storage.arrows and storage.arrows[player_index]
  if not arrows then return false end
  local destroyed = false
  for _,arrow in pairs(arrows) do
    if arrow.valid then
      arrow.destroy()
      destroyed = true
    end
  end
  storage.arrows[player_index] = nil
  return destroyed
end

-- Belt is orphan if it has no neighbour or neighbour is still ghost
-- Factorio 2.1: LuaEntity::neighbours was removed; the other end of an underground belt is underground_belt_neighbour
function belt_is_orphan(entity)
  local neighbour = entity.underground_belt_neighbour
  return not (neighbour and neighbour.type == "underground-belt")
end

-- Check neighbour of underground belt and remove marker if present
function update_belt_neighbour(entity)
  local neighbour = entity.underground_belt_neighbour
  if neighbour and neighbour.type == "underground-belt" then
    delete_arrow(neighbour)
  end
end

-- Returns maximum number of underground connections this entity can have
function max_pipe_connections(entity)
  local count = 0
  for i,connection in pairs(entity.prototype.fluidbox_prototypes[1].pipe_connections) do
    -- Only counting underground connections, we do not care about the surface world
    if connection.connection_type == "underground" then
      count = count + 1
    end
  end
  -- game.print(entity.name..": "..count.." underground connections cached")
  return count
end

-- Rerturns how many underground pipes are actually connected to this entity
function count_pipe_connections(entity)
  local count = 0
  -- Factorio 2.1: LuaEntity::fluidbox was removed, pipe connections are read on the entity
  for i,pipe in pairs(entity.get_fluid_box_pipe_connections(1) or {}) do
    -- Only counting underground connections, we do not care about the surface world
    if pipe.target and pipe.connection_type == "underground" then
      count = count + 1
    end
  end
  return count
end

-- Count connections and compare to max, determine if orphan based on settings
-- Max connections is optional to allow for caching values when searching many pipes
function pipe_is_orphan(entity, max_connections)
  max_connections = max_connections or max_pipe_connections(entity)
  if max_connections == 0 then
    -- modded pipe has no underground connections therefore can never be an orphan
    return false
  end
  local pipe_count = count_pipe_connections(entity)
  if settings.global["orphan-finder-underground-mode"].value == "strict" then
    -- Strict mode, only considered an orphan if no underground connections
    return pipe_count == 0
  else
    -- Loose mode, considered an orphan if less than maximum underground connections
    return pipe_count < max_connections
  end
end

-- Check neighbours of underground pipe and remove arrow if they are no longer orphans
function update_pipe_neighbours(entity)
  -- Factorio 2.1: LuaEntity::neighbours was removed; fluidbox_neighbours groups them by fluid box
  for i,neighbour in pairs(entity.fluidbox_neighbours[1] or {}) do
    if not pipe_is_orphan(neighbour) then
      delete_arrow(neighbour)
    end
  end
end

-- A real second end resolves the same orphan, whoever completed the ghost.
local function on_built(event)
  if not has_markers() then return end
  local entity = event.entity
  if not (entity and entity.valid) then return end
  if entity.type == "underground-belt" then
    update_belt_neighbour(entity)
  elseif entity.type == "pipe-to-ground" then
    update_pipe_neighbours(entity)
  end
end
local build_filters = {
  {filter = "type", type = "underground-belt"},
  {filter = "type", type = "pipe-to-ground"}
}
script.on_event(defines.events.on_built_entity, on_built, build_filters)
script.on_event(defines.events.on_robot_built_entity, on_built, build_filters)
script.on_event(defines.events.script_raised_revive, on_built, build_filters)
script.on_event(defines.events.script_raised_built, on_built, build_filters)
script.on_event(defines.events.on_space_platform_built_entity, on_built, build_filters)

-- Player rotated pipe, does this connect it to another?
script.on_event(defines.events.on_player_rotated_entity, function(event)
  if has_markers() and event.entity.type == "pipe-to-ground" then
    update_pipe_neighbours(event.entity)
    if not pipe_is_orphan(event.entity) then
      delete_arrow(event.entity)
    end
  end
end)

-- Remove a marker only after mining succeeds; a failed attempt leaves the target.
local function on_removed(event)
  if event.entity.valid then delete_arrow(event.entity) end
end
script.on_event(defines.events.on_player_mined_entity, on_removed, build_filters)
script.on_event(defines.events.on_robot_mined_entity, on_removed, build_filters)
script.on_event(defines.events.on_space_platform_mined_entity, on_removed, build_filters)
script.on_event(defines.events.on_entity_died, on_removed, build_filters)
script.on_event(defines.events.script_raised_destroy, on_removed, build_filters)

-- Surface cleanup can invalidate markers without individual mining or death events.
local function prune_markers()
  if not has_markers() then return end
  for owner, arrows in pairs(storage.arrows) do
    for unit, arrow in pairs(arrows) do
      if not arrow.valid then arrows[unit] = nil end
    end
    if not next(arrows) then storage.arrows[owner] = nil end
  end
end
script.on_event(defines.events.on_surface_cleared, prune_markers)
script.on_event(defines.events.on_surface_deleted, prune_markers)

script.on_event({defines.events.on_player_left_game, defines.events.on_player_removed}, function(event)
  clear_arrows(event.player_index)
end)

-- Shortcut pressed
script.on_event("find-orphans", function(event)
  ---@diagnostic disable-next-line: undefined-field
    local player_index = event.player_index
    local player = game.players[player_index]
    if not clear_arrows(player_index) then
      -- if no markers were found to be removed then we should look for orphans
      local count = 0
      local search_range = tonumber(settings.global["orphan-finder-search-range"].value)
      -- Belts
      local belts = player.surface.find_entities_filtered{
        position = player.position,
        radius = search_range,
        type = "underground-belt"
      }
      for _,belt in pairs(belts) do
        if belt_is_orphan(belt) then
          create_arrow(belt, player_index)
          count = count + 1
        end
      end
      -- Pipes, don't bother if search mode is "none"
      if settings.global["orphan-finder-underground-mode"].value ~= "none" then
        local pipes = player.surface.find_entities_filtered{
          position = player.position,
          radius = search_range,
          type = "pipe-to-ground"
        }
        -- Create cache of max pipe counts so we don't have to count prototype connections again for every single underground pipe in the search area
        local max_cache = {}
        for _,pipe in pairs(pipes) do
          max_cache[pipe.name] = max_cache[pipe.name] or max_pipe_connections(pipe)
          local max_pipes = max_cache[pipe.name]
          if pipe_is_orphan(pipe, max_pipes) then
            create_arrow(pipe, player_index)
            count = count + 1
          end
        end
      end
      -- How many, if any, were found?
      if count == 0 then
        player.print{"orphans.found-none"}
      elseif count == 1 then
        player.print{"orphans.found-one"}
      else
        player.print{"orphans.found-many", count}
      end
    else
      -- markers were found and removed therefore we are not looking for orphans
      player.print{"orphans.markers-cleared"}
    end
  end)