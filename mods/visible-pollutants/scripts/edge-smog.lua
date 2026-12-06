local EdgeSmog = {}

local bands = { "left", "right", "top", "bottom" }
local widget_prefix = "visible_pollutants_edge_smog_"
local style_prefix = "visible-pollutants-edge-smog-strip-"
local show_at, keep_at = 0.90, 0.80

local function get_state(index)
  local players = storage.edge_smog_players
  return players and players[index]
end

local function widget_shown(widget)
  return widget and widget.valid and widget.visible
end

function EdgeSmog.hide(index)
  local state = get_state(index)
  if not state or not state.shown then return end
  for _, widget in pairs(state.widgets) do
    if widget_shown(widget) then widget.visible = false end
  end
  state.shown = false
end

function EdgeSmog.remove(index)
  local state = get_state(index)
  if not state then return end
  for _, widget in pairs(state.widgets) do
    if widget.valid then widget.destroy() end
  end
  storage.edge_smog_players[index] = nil
  if not next(storage.edge_smog_players) then storage.edge_smog_players = nil end
end

function EdgeSmog.hide_all()
  for index in pairs(storage.edge_smog_players or {}) do EdgeSmog.hide(index) end
end

function EdgeSmog.on_moved(player)
  local state = get_state(player.index)
  if not state or not state.shown then return end
  local position = player.position
  -- Drop a stale mask after a jump without blinking on every ordinary step.
  if math.abs(position.x - state.x) >= 16 or math.abs(position.y - state.y) >= 16 then
    EdgeSmog.hide(player.index)
  end
end

local function layout(width, height, view_settings)
  -- Coordinates are in GUI units. Reserve the corners, side menu, minimap and quickbar.
  local side = math.floor(width * 0.11)
  local depth = math.floor(height * 0.12)
  local left_top = math.max(depth, 140, math.floor(height * 0.23))
  local right_top = view_settings.show_minimap and math.max(left_top, 410) or left_top
  local side_bottom = height - math.max(depth, 120)
  -- In this pack the top-left mod toolbar and status text extend past the vanilla menu.
  local top_left = math.max(side, 900)
  local top_right = width - math.max(side, 340)
  local rects = {
    { x = 0, y = left_top, w = side, h = side_bottom - left_top },
    { x = width - side, y = right_top, w = side, h = side_bottom - right_top },
    { x = top_left, y = 0, w = top_right - top_left, h = depth },
  }
  if not view_settings.show_controller_gui and not view_settings.show_quickbar
      and not view_settings.show_shortcut_bar and not view_settings.show_tool_bar
      and not view_settings.show_alert_gui and not view_settings.show_hotkey_suggestions
      and not view_settings.show_crafting_queue then
    rects[4] = { x = top_left, y = height - depth, w = top_right - top_left, h = depth }
  end
  return rects
end

local function project(player)
  if player.controller_type ~= defines.controllers.character or player.render_mode ~= defines.render_mode.game then return end
  local res, scale, zoom, density = player.display_resolution, player.display_scale, player.zoom, player.display_density_scale
  if scale <= 0 or zoom <= 0 or density <= 0 then return end
  local width, height = res.width / scale, res.height / scale
  if width < 820 or height < 540 then return end
  -- World tiles use physical DPI; the widgets use GUI units independently of world zoom.
  return player.position, width, height, scale, 32 * zoom * density / scale
end

local function blocks_selection(player, rect, i, position, width, height, tiles_scale)
  local entity = player.selected
  if not entity or not entity.valid then return false end
  if i == 2 and player.game_view_settings.show_entity_tooltip then return true end
  local box = entity.selection_box
  if not box or box.orientation then return true end
  local top, bottom = box.left_top, box.right_bottom
  local left = width * 0.5 + (top.x - position.x) * tiles_scale - 16
  local right = width * 0.5 + (bottom.x - position.x) * tiles_scale + 16
  local above = height * 0.5 + (top.y - position.y) * tiles_scale - 16
  local below = height * 0.5 + (bottom.y - position.y) * tiles_scale + 16
  return left < rect.x + rect.w and right > rect.x and above < rect.y + rect.h and below > rect.y
end

function EdgeSmog.on_selection_changed(player)
  local state = get_state(player.index)
  if not state or not state.shown then return end
  local position, width, height, _, tiles_scale = project(player)
  if not position then EdgeSmog.hide(player.index); return end
  for i, widget in pairs(state.widgets) do
    if widget_shown(widget) and blocks_selection(player, state.rects[i], i, position, width, height, tiles_scale) then
      widget.visible = false
    end
  end
end

local function is_dense(surface, rect, i, position, width, height, tile_scale, seen, limit)
  -- At most three samples per strip, shared when two points land in the same chunk.
  for j = 1, 3 do
    local along = (j - 0.5) / 3
    local px = rect.x + rect.w * (i < 3 and 0.5 or along)
    local py = rect.y + rect.h * (i < 3 and along or 0.5)
    local point = { x = position.x + (px - width * 0.5) / tile_scale,
      y = position.y + (py - height * 0.5) / tile_scale }
    local key = Grid.key_from_map_position(point)
    local thickness = seen[key]
    if thickness == nil then
      thickness = Pollution.thickness(surface, point)
      seen[key] = thickness
    end
    if thickness < limit then return false end
  end
  return true
end

local function show_band(player, state, i, rect, scale)
  local old, widget = state.rects[i], state.widgets[i]
  if not widget or not widget.valid then
    local name = widget_prefix .. bands[i]
    local screen = player.gui.screen
    widget = screen[name]
    if widget and widget.type ~= "empty-widget" then widget.destroy(); widget = nil end
    widget = widget or screen.add {
      type = "empty-widget", name = name, style = style_prefix .. bands[i],
      ignored_by_interaction = true, visible = false,
    }
    state.widgets[i], old = widget, nil
  end
  if not old or old.scale ~= scale or old.x ~= rect.x or old.y ~= rect.y or old.w ~= rect.w or old.h ~= rect.h then
    widget.location = { math.floor(rect.x * scale), math.floor(rect.y * scale) }
    widget.style.size = { rect.w, rect.h }
    -- Hidden bands keep the last *applied* layout, not the latest target layout.
    rect.scale = scale
    state.rects[i] = rect
  end
  if not widget.visible then widget.visible = true end
end

function EdgeSmog.update(player)
  local index = player.index
  if not player.mod_settings[Settings.EdgeSmog].value then EdgeSmog.remove(index); return end
  if player.opened_gui_type ~= defines.gui_type.none or player.cursor_ghost then EdgeSmog.hide(index); return end
  local cursor = player.cursor_stack
  if cursor and cursor.valid_for_read then EdgeSmog.hide(index); return end
  local surface = player.surface
  if not surface.pollutant_type then EdgeSmog.hide(index); return end
  local position, width, height, scale, tile_scale = project(player)
  if not position then EdgeSmog.hide(index); return end

  local rects, seen = layout(math.floor(width), math.floor(height), player.game_view_settings), {}
  local state = get_state(index)
  if state and not state.styled then
    -- Older saved state can contain GUI sprites in place of styled strips.
    for _, widget in pairs(state.widgets) do if widget.valid then widget.destroy() end end
    state.widgets, state.rects, state.styled = {}, {}, true
  end
  local shown = false
  for i = 1, #bands do
    local widget = state and state.widgets[i]
    local visible = widget_shown(widget)
    local rect = rects[i]
    if rect and rect.w > 0 and rect.h > 0
        and not blocks_selection(player, rect, i, position, width, height, tile_scale)
        and is_dense(surface, rect, i, position, width, height, tile_scale, seen, visible and keep_at or show_at) then
      if not state then
        state = { widgets = {}, rects = {}, styled = true }
        if not storage.edge_smog_players then storage.edge_smog_players = {} end
        storage.edge_smog_players[index] = state
      end
      show_band(player, state, i, rect, scale)
      shown = true
    elseif visible then
      widget.visible = false
    end
  end
  if state then
    state.shown = shown
    state.x, state.y = position.x, position.y
  end
end

return EdgeSmog
