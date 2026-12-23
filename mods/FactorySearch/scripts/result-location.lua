local add_vector = math2d.position.add
local subtract_vector = math2d.position.subtract
local rotate_vector = math2d.position.rotate_vector

local LINE_COLOR = { r = 0, g = 0.9, b = 0, a = 1 }
local LINE_WIDTH = 4
local HALF_WIDTH = (LINE_WIDTH / 2) / 32  -- 32 pixels per tile
local ARROW_TARGET_OFFSET = { 0, -0.75 }
local ARROW_ORIENTATED_OFFSET = { 0, -4 }

local ResultLocation = {}
local DRAW_BATCH = 96

-- Rendering expires the objects, not our list of handles. Keep no permanent
-- tick callback just to retain that list, and leave duration zero indefinite.
local expiry_active = false
local function expire(event)
  local pending = false
  for id, markers in pairs(storage.fs_markers or {}) do
    if markers.expires then
      if markers.expires <= event.tick then
        storage.fs_markers[id] = nil
        if storage.fs_draws then storage.fs_draws[id] = nil end
      else
        pending = true
      end
    end
  end
  if not pending then
    script.on_nth_tick(120, nil)
    expiry_active = false
  end
end
local function watch_expiry()
  if expiry_active then return end
  script.on_nth_tick(120, expire)
  expiry_active = true
end
function ResultLocation.on_load()
  for _, markers in pairs(storage.fs_markers or {}) do
    if markers.expires then watch_expiry(); break end
  end
end

-- Highlights may outlive their window. Adopt a pre-index save once for all
-- players instead of walking every rectangle on each character swap.
local function registry()
  if storage.fs_markers_indexed then return storage.fs_markers end
  local entries = {}
  for _, object in pairs(rendering.get_all_objects("FactorySearch")) do
    local viewers = object.valid and object.players
    local viewer = viewers and viewers[1]
    if viewer and viewer.valid and object.surface.valid then
      local id = viewer.index
      local markers = entries[id] or {index = object.surface.index}
      entries[id] = markers
      markers[#markers + 1] = object
      if object.type == "sprite" then
        local target = object.target
        local old = target and target.entity
        local saved = storage.fs_markers and storage.fs_markers[id]
        markers.arrow = object
        markers.character = old and old.valid and old.unit_number or (saved and saved.character)
      end
    end
  end
  storage.fs_markers, storage.fs_markers_indexed = entries, true
  return entries
end

local function release(entries, id, surface_index)
  local markers = entries[id]
  if not markers or (surface_index and markers.index ~= surface_index) then return end
  entries[id] = nil
  if storage.fs_draws then storage.fs_draws[id] = nil end
  for _, object in ipairs(markers) do if object.valid then object.destroy() end end
end

function ResultLocation.clear_markers(player, surface_index)
  release(registry(), player.index, surface_index)
end

function ResultLocation.clear_surface(index, all_only)
  local entries = registry()
  for id, markers in pairs(entries) do
    if not all_only or markers.all_surfaces then release(entries, id, index) end
  end
end

---@param player LuaPlayer
---@param surface LuaSurface
---@param selection_boxes BoundingBox[]
function ResultLocation.draw_markers(player, surface, selection_boxes, markers, first, last)
  local time_to_live = markers.expires and markers.expires - game.tick or 0
  if markers.expires and time_to_live <= 0 then return end
  for index = first or 1, last or #selection_boxes do
    local selection_box = selection_boxes[index]
    if selection_box.orientation and selection_box.orientation ~= 0 then
      local angle = selection_box.orientation * 360

      -- Four corners
      local left_top = selection_box.left_top
      local right_bottom = selection_box.right_bottom
      local right_top = {x = right_bottom.x, y = left_top.y}
      local left_bottom = {x = left_top.x, y = right_bottom.y}

      -- Extend the end of each line by HALF_WIDTH so that corners are still right angles despite `width`
      local lines = {
        {from = {x = left_top.x - HALF_WIDTH, y = left_top.y}, to = {x = right_top.x + HALF_WIDTH, y = right_top.y}},  -- Top
        {from = {x = left_bottom.x - HALF_WIDTH, y = left_bottom.y}, to = {x = right_bottom.x + HALF_WIDTH, y = right_bottom.y}},  -- Bottom
        {from = {x = left_top.x, y = left_top.y - HALF_WIDTH}, to = {x = left_bottom.x, y = left_bottom.y + HALF_WIDTH}},  -- Left
        {from = {x = right_top.x, y = right_top.y - HALF_WIDTH}, to = {x = right_bottom.x, y = right_bottom.y + HALF_WIDTH}},  -- Right
      }

      local center = {x = (left_top.x + right_bottom.x) / 2, y = (left_top.y + right_bottom.y) / 2}
      for _, line in pairs(lines) do
        -- Translate each point to origin, rotate, then translate back
        local rotated_from = add_vector(rotate_vector(subtract_vector(line.from, center), angle), center)
        local rotated_to = add_vector(rotate_vector(subtract_vector(line.to, center), angle), center)

        markers[#markers + 1] = rendering.draw_line{
          color = LINE_COLOR,
          width = LINE_WIDTH,
          from = rotated_from,
          to = rotated_to,
          surface = surface,
          time_to_live = time_to_live,
          players = {player},
        }
      end
    else
      markers[#markers + 1] = rendering.draw_rectangle{
        color = LINE_COLOR,
        width = LINE_WIDTH,
        filled = false,
        left_top = selection_box.left_top,
        right_bottom = selection_box.right_bottom,
        surface = surface,
        time_to_live = time_to_live,
        players = {player},
      }
    end
  end
end

---@param player LuaPlayer
---@param surface LuaSurface
---@param selection_box BoundingBox
function ResultLocation.draw_chart_marker(player, surface, selection_box, markers)
  local time_to_live = markers.expires and markers.expires - game.tick or 0
  markers[#markers + 1] = rendering.draw_rectangle{
    color = LINE_COLOR,
    width = LINE_WIDTH * 16,
    filled = false,
    left_top = selection_box.left_top,
    right_bottom = selection_box.right_bottom,
    surface = surface,
    time_to_live = time_to_live,
    players = {player},
    render_mode = "chart",
  }
end

---@param player LuaPlayer
---@param surface LuaSurface
---@param position MapPosition
function ResultLocation.draw_arrow(player, surface, position, markers)
  local character = player.character
  if not character then
    local se = remote.interfaces["space-exploration"]
    if se and se.get_player_character then
      character = remote.call("space-exploration", "get_player_character", { player = player })
    end
  end
  if not player.valid or not surface.valid or storage.fs_markers[player.index] ~= markers then return end
  if character and character.valid and character.surface == surface and not (character.position.x == position.x and character.position.y == position.y) then
    -- Skip arrow if positions are identical (i.e. target is character)
    markers.character = character.unit_number
    markers.arrow = rendering.draw_sprite{
      sprite = "fs_arrow",
      x_scale = 1,
      y_scale = 1,
      target = {entity=character, offset=ARROW_TARGET_OFFSET},
      orientation_target = position,
      oriented_offset = ARROW_ORIENTATED_OFFSET,
      surface = surface,
      time_to_live = markers.expires and markers.expires - game.tick or 0,
      players = {player},
    }
    markers[#markers + 1] = markers.arrow
  end
end

local function resolve_surface(player, data)
  local player_data = storage.players[player.index]
  local force = player_data and player_data.result_force
  if not (force and force.valid and force == player.force) then return end

  -- Both surface names and indices can be reused. Tags only carry the lookup key;
  -- the result view retains the actual surface object from the scan.
  local surfaces = player_data.result_surfaces
  local surface = surfaces and surfaces[data.surface_index]
  if not (surface and surface.valid) then return end
  local block = data.block
  if block then
    local view = player_data.result_sort
    if not (view and view.blocks and view.blocks[block.id] == block and block.surface == surface and block.grid.valid) then return end
  end
  return surface
end

---@param player LuaPlayer
---@param data ResultLocationData
function ResultLocation.highlight(player, data)
  local surface = resolve_surface(player, data)
  if not surface then return false end

  ResultLocation.clear_markers(player)
  local duration = player.mod_settings["fs-highlight-duration"].value * 60
  local markers = {index = surface.index, all_surfaces = storage.players[player.index].result_all_surfaces,
    expires = duration > 0 and game.tick + duration or nil}
  storage.fs_markers[player.index] = markers
  if markers.expires then watch_expiry() end
  local boxes = data.selection_boxes
  ResultLocation.draw_markers(player, surface, boxes, markers, 1, math.min(#boxes, DRAW_BATCH))
  ResultLocation.draw_arrow(player, surface, data.position, markers)
  if not player.valid or storage.fs_markers[player.index] ~= markers then return false end
  if resolve_surface(player, data) ~= surface then
    ResultLocation.clear_markers(player)
    return false
  end
  ResultLocation.draw_chart_marker(player, surface, data.group_selection_box, markers)
  if #boxes > DRAW_BATCH then
    storage.fs_draws = storage.fs_draws or {}
    storage.fs_draws[player.index] = {surface = surface, force = player.force, markers = markers,
      boxes = boxes, first = DRAW_BATCH + 1}
    Search.sync_tick()
  end
  return true
end

-- One observer per tick. The chart outline and arrow are already visible.
-- A closed window may intentionally leave highlights; a changed team never does.
function ResultLocation.draw_next()
  local queue = storage.fs_draws
  local id = storage.fs_draw_cursor
  if not (id and queue[id]) then id = next(queue) end
  if not id then return end
  local job = queue[id]
  storage.fs_draw_cursor = next(queue, id) or next(queue)
  local player, markers = game.get_player(id), job.markers
  if storage.fs_markers[id] ~= markers then queue[id] = nil; return end
  if not player or not job.surface.valid or not job.force.valid or player.force ~= job.force then
    release(storage.fs_markers, id)
    return
  end
  if markers.expires and game.tick >= markers.expires then queue[id] = nil; return end
  local last = math.min(#job.boxes, job.first + DRAW_BATCH - 1)
  ResultLocation.draw_markers(player, job.surface, job.boxes, markers, job.first, last)
  if last == #job.boxes then queue[id] = nil else job.first = last + 1 end
end

---@param player LuaPlayer
---@param data ResultLocationData
function ResultLocation.open(player, data)
  local surface = resolve_surface(player, data)
  if not surface then return false end

  local owner = storage.players[player.index]
  local view = owner.result_sort
  local position = data.position
  local zoom_level = player.mod_settings["fs-initial-zoom"].value * player.display_resolution.width / 1920

  player.set_controller{
    type = defines.controllers.remote,
    position = position,
    surface = surface,
  }
  -- Controller changes can close the window or invalidate the current search.
  if not player.valid or player.surface ~= surface or storage.players[player.index] ~= owner
      or owner.result_sort ~= view or resolve_surface(player, data) ~= surface then return false end
  local refs = owner.refs
  if not refs.frame.valid then return false end
  player.zoom = zoom_level
  if not owner.pinned then player.opened = refs.frame end
  if not player.valid or player.surface ~= surface or not refs.frame.valid or storage.players[player.index] ~= owner
      or owner.result_sort ~= view or resolve_surface(player, data) ~= surface then return false end
  refs.frame.visible = true
  player.set_shortcut_toggled("search-factory", true)

  return ResultLocation.highlight(player, data)
end

-- Move arrow to new character when jetpack is activated
local function on_character_swapped_event(data)
  local replacement = data.new_character
  if not (data.old_unit_number and replacement and replacement.valid) then return end
  for _, markers in pairs(registry()) do
    if markers.arrow and markers.character == data.old_unit_number and markers.arrow.valid then
      if markers.arrow.surface == replacement.surface then
        markers.arrow.target = {entity=replacement, offset=ARROW_TARGET_OFFSET}
        markers.character = replacement.unit_number
      else
        markers.arrow.destroy()
      end
    end
  end
end
remote.add_interface("FactorySearch", {on_character_swapped = on_character_swapped_event})

return ResultLocation