local Styles = require("scripts.edge-smog-styles")
local EdgeSmog = {}

local bands = Styles.bands
local widget_prefix = "visible_pollutants_edge_smog_"
local rise_ticks, fall_ticks = 90, 120 -- full-scale travel at 60 UPS: 1.5 s / 2 s
local offsets = { { -32, 0 }, { 32, 0 }, { 0, -32 }, { 0, 32 } }
local layouts = {} -- pure geometry, never saved
local styles = {}
for i, band in ipairs(bands) do
  local names = {}
  for level = 1, Styles.steps do names[level] = Styles.name(band, level) end
  styles[i] = names
end

local function get_state(index)
  local players = storage.edge_smog_players
  return players and players[index]
end

local function hide_widget(widget)
  if widget and widget.valid and widget.visible then widget.visible = false end
end

local function clear_band(band)
  hide_widget(band.widget)
  band.from, band.target, band.level, band.blocked = 0, 0, 0, nil
end

local function cancel_fade(index)
  local active = storage.edge_smog_fades
  if active then active[index] = nil end
end

function EdgeSmog.hide(index)
  cancel_fade(index)
  local state = get_state(index)
  if not state then return end
  if state.strips then
    for _, band in pairs(state.strips) do clear_band(band) end
  else -- pre-fade saves can deliver events before their first camera poll
    for _, widget in pairs(state.widgets) do hide_widget(widget) end
  end
  state.x, state.y = nil, nil
end

local function cancel_request(index)
  local q = storage.edge_smog_requests
  local r = q and q.pending[index]
  if not r then return end
  local before, after = r.previous, r.following
  if before then q.pending[before].following = after else q.first = after end
  if after then q.pending[after].previous = before else q.last = before end
  q.pending[index] = nil
end

function EdgeSmog.request(index)
  local q = storage.edge_smog_requests
  if not q then q = { pending = {} }; storage.edge_smog_requests = q end
  if q.pending[index] then return end
  local previous = q.last
  if previous then q.pending[previous].following = index else q.first = index end
  q.pending[index], q.last = { previous = previous, due = game.tick + 1 }, index
end

function EdgeSmog.remove(index)
  layouts[index] = nil
  cancel_fade(index)
  cancel_request(index)
  if storage.edge_smog_last_poll then storage.edge_smog_last_poll[index] = nil end
  local state = get_state(index)
  if not state then return end
  for _, entry in pairs(state.strips or state.widgets) do
    local widget = entry
    if state.strips then widget = entry.widget end
    if widget and widget.valid then widget.destroy() end
  end
  storage.edge_smog_players[index] = nil
  if not next(storage.edge_smog_players) then storage.edge_smog_players = nil end
end

function EdgeSmog.hide_all()
  for index in pairs(storage.edge_smog_players or {}) do EdgeSmog.hide(index) end
end

local function watched(band)
  return band.blocked or band.level > 0 or band.target > 0
end

local function active(state)
  if not state then return false end
  if not state.strips then return state.shown end
  for _, band in pairs(state.strips) do
    if watched(band) then return true end
  end
  return false
end

-- Pure geometry only (no handles or sampled air). A local miss after load is equivalent to a hit.
local function layout(index, width, height, view_settings)
  local minimap = view_settings.show_minimap
  local bottom = not (view_settings.show_controller_gui or view_settings.show_quickbar
    or view_settings.show_shortcut_bar or view_settings.show_tool_bar or view_settings.show_alert_gui
    or view_settings.show_hotkey_suggestions or view_settings.show_crafting_queue)
  local cached = layouts[index]
  if cached and cached.width == width and cached.height == height and cached.minimap == minimap and cached.bottom == bottom then
    return cached.rects
  end
  -- Coordinates are in GUI units. Reserve the corners, side menu, minimap and quickbar.
  local side = math.floor(width * 0.11)
  local depth = math.floor(height * 0.12)
  local left_top = math.max(depth, 140, math.floor(height * 0.23))
  local right_top = minimap and math.max(left_top, 410) or left_top
  local side_bottom = height - math.max(depth, 120)
  -- In this pack the top-left mod toolbar and status text extend past the vanilla menu.
  local top_left = math.max(side, 900)
  local top_right = width - math.max(side, 340)
  local rects = {
    { x = 0, y = left_top, w = side, h = side_bottom - left_top },
    { x = width - side, y = right_top, w = side, h = side_bottom - right_top },
    { x = top_left, y = 0, w = top_right - top_left, h = depth },
  }
  if bottom then
    rects[4] = { x = top_left, y = height - depth, w = top_right - top_left, h = depth }
  end
  layouts[index] = {width = width, height = height, minimap = minimap, bottom = bottom, rects = rects}
  return rects
end

local function eligible(player)
  if player.controller_type ~= defines.controllers.character or player.render_mode ~= defines.render_mode.game
      or player.opened_gui_type ~= defines.gui_type.none or player.cursor_ghost then return false end
  local cursor = player.cursor_stack
  return not (cursor and cursor.valid_for_read)
end

local function project(player, position)
  local res, scale, zoom, density = player.display_resolution, player.display_scale, player.zoom, player.display_density_scale
  if scale <= 0 or zoom <= 0 or density <= 0 then return end
  local width, height = res.width / scale, res.height / scale
  if width < 820 or height < 540 then return end
  -- World tiles use physical DPI; the widgets use GUI units independently of world zoom.
  return position or player.position, width, height, scale, 32 * zoom * density / scale
end

local function project_selection(player, entity, position, width, height, tile_scale)
  if not entity or not entity.valid then return end
  local box = entity.selection_box
  if not box or box.orientation then return true end
  local a, b = box.left_top, box.right_bottom
  return { left = width * 0.5 + (a.x - position.x) * tile_scale - 16,
    right = width * 0.5 + (b.x - position.x) * tile_scale + 16,
    top = height * 0.5 + (a.y - position.y) * tile_scale - 16,
    bottom = height * 0.5 + (b.y - position.y) * tile_scale + 16,
    tooltip = player.game_view_settings.show_entity_tooltip }
end

local function blocks_selection(box, rect, i)
  return box and (box == true or (i == 2 and box.tooltip) or (box.left < rect.x + rect.w
    and box.right > rect.x and box.top < rect.y + rect.h and box.bottom > rect.y))
end

local function protect_selection(player, state, position)
  local index = player.index
  if not state.strips then EdgeSmog.hide(index); EdgeSmog.request(index); return end
  local entity, box = player.selected, nil
  if entity and entity.valid then
    if not eligible(player) then EdgeSmog.hide(index); return end
    local pos, width, height, _, tile_scale = project(player, position)
    if not pos then EdgeSmog.hide(index); return end
    box = project_selection(player, entity, pos, width, height, tile_scale)
  end
  for i, band in pairs(state.strips) do
    if band.rect and watched(band) then
      if blocks_selection(box, band.rect, i) then
        if not band.blocked then clear_band(band); band.blocked = true end
      elseif band.blocked then
        band.blocked = nil
        EdgeSmog.request(index)
      end
    end
  end
end

function EdgeSmog.on_selection_changed(player)
  local state = get_state(player.index)
  if active(state) then protect_selection(player, state) end
end

function EdgeSmog.on_moved(player)
  local state = get_state(player.index)
  if not active(state) or not state.x then return end
  local position = player.position
  -- Compare consecutive position events, not total travel during a multiplayer poll round.
  if math.abs(position.x - state.x) >= 16 or math.abs(position.y - state.y) >= 16 then
    EdgeSmog.hide(player.index)
    EdgeSmog.request(player.index)
  else
    state.x, state.y = position.x, position.y
    protect_selection(player, state, position)
  end
end

local point = {} -- scratch for synchronous chunk reads only
local function thickness(surface, seen, x, y)
  local key = Grid.cell_key(x, y)
  local value = seen[key]
  if value == nil then
    point.x, point.y = x * 32 + 16, y * 32 + 16
    value = Pollution.thickness(surface, point)
    seen[key] = value
  end
  return value
end

local function strength(surface, seen, position, i)
  -- Bilinear weights equal the area in each chunk of a 32x32 world square one chunk away.
  -- A scroll wheel changes only the projection of the selection box, never these coordinates.
  local offset = offsets[i]
  local u, v = (position.x + offset[1]) / 32 - 0.5, (position.y + offset[2]) / 32 - 0.5
  local x, y = math.floor(u), math.floor(v)
  local fx, fy = u - x, v - y
  local a = thickness(surface, seen, x, y)
  local b = fx == 0 and a or a + fx * (thickness(surface, seen, x + 1, y) - a)
  if fy ~= 0 then
    local c = thickness(surface, seen, x, y + 1)
    if fx ~= 0 then c = c + fx * (thickness(surface, seen, x + 1, y + 1) - c) end
    b = b + fy * (c - b)
  end
  local t = math.max(0, math.min(1, (b - 0.80) / (0.90 - 0.80)))
  return t * t * (3 - 2 * t)
end

local function alpha_at(band, tick)
  local from, target = band.from, band.target
  if from == target then return target end
  local elapsed = tick - band.since
  if target > from then return math.min(target, from + elapsed / rise_ticks) end
  return math.max(target, from - elapsed / fall_ticks)
end

local function set_rect(band, rect, scale)
  local old = band.rect
  if old and old.scale == scale and old.x == rect.x and old.y == rect.y and old.w == rect.w and old.h == rect.h then return end
  -- Compare scalars, not identity with a local cache that is rebuilt after load.
  band.rect = { x = rect.x, y = rect.y, w = rect.w, h = rect.h, scale = scale }
  band.resize = true
end

local function display(player, i, band, alpha)
  local level = math.floor(alpha * Styles.steps + 0.5)
  local widget = band.widget
  if level == 0 then
    if band.level ~= 0 then hide_widget(widget); band.level = 0 end
    return
  end
  local rect, changed = band.rect, band.level ~= level
  if not widget or not widget.valid then
    local id, name = widget_prefix .. bands[i], styles[i][level]
    local screen = player.gui.screen
    widget = screen[id]
    if widget and widget.type ~= "empty-widget" then widget.destroy(); widget = nil end
    if widget then widget.style = name
    else
      widget = screen.add { type = "empty-widget", name = id, style = name,
        ignored_by_interaction = true, visible = false }
    end
    band.widget, band.resize, changed = widget, true, true
  elseif changed then widget.style = styles[i][level] -- clears style overrides
  elseif not band.resize then return end
  if changed or band.resize then widget.style.size = { rect.w, rect.h } end
  if band.resize then
    widget.location = { math.floor(rect.x * rect.scale), math.floor(rect.y * rect.scale) }
    band.resize = nil
  end
  if band.level == 0 or not widget.visible then widget.visible = true end
  band.level = level
end

local function adopt(state)
  state.strips = {}
  for i, widget in pairs(state.widgets or {}) do
    if widget.valid then
      widget.visible = false
      if widget.type == "empty-widget" then
        state.strips[i] = { widget = widget, from = 0, target = 0, level = 0 }
      else widget.destroy() end
    end
  end
  state.widgets, state.rects, state.styled, state.shown = nil, nil, nil, nil
end

function EdgeSmog.update(player)
  local index = player.index
  cancel_request(index)
  if not player.mod_settings[Settings.EdgeSmog].value then EdgeSmog.remove(index); return end
  if not eligible(player) then EdgeSmog.hide(index); return end
  local surface = player.surface
  if not surface.pollutant_type then EdgeSmog.hide(index); return end
  local position, width, height, scale, tile_scale = project(player)
  if not position then EdgeSmog.hide(index); return end

  local tick = game.tick
  local last = storage.edge_smog_last_poll
  if not last then last = {}; storage.edge_smog_last_poll = last end
  if last[index] == tick then return end -- urgent and regular polls can land on the same tick
  last[index] = tick
  local rects, seen = layout(index, math.floor(width), math.floor(height), player.game_view_settings), {}
  local box = project_selection(player, player.selected, position, width, height, tile_scale)
  local state = get_state(index)
  if state and not state.strips then adopt(state) end
  local pending = false
  for i = 1, #bands do
    local band = state and state.strips[i]
    local rect = rects[i]
    if rect and rect.w > 0 and rect.h > 0 and not blocks_selection(box, rect, i) then
      local target = strength(surface, seen, position, i)
      if band or target > 0 then
        if not state then
          state = { strips = {} }
          if not storage.edge_smog_players then storage.edge_smog_players = {} end
          storage.edge_smog_players[index] = state
        end
        if not band then
          band = { from = 0, target = 0, level = 0 }
          state.strips[i] = band
        end
        band.blocked = nil
        local alpha = alpha_at(band, tick)
        if target ~= band.target then band.from, band.target, band.since = alpha, target, tick
        elseif alpha == target then band.from = target end
        set_rect(band, rect, scale)
        display(player, i, band, alpha)
        pending = pending or alpha ~= target
      end
    elseif band then
      local blocked = rect and rect.w > 0 and rect.h > 0 and watched(band)
      clear_band(band)
      band.blocked = blocked or nil
    end
  end
  if state then
    state.x, state.y, state.surface = position.x, position.y, surface.index
  end
  if pending then
    if not storage.edge_smog_fades then storage.edge_smog_fades = {} end
    storage.edge_smog_fades[index] = true
  else cancel_fade(index) end
end

-- At most two extra polls per tick, FIFO and coalesced by player index.
-- Unlink on cancel so repeated lifecycle events never grow a tail of dead requests.
function EdgeSmog.service_requests(tick)
  local q = storage.edge_smog_requests
  if not q then return end
  for _ = 1, 2 do
    local index = q.first
    if not index or q.pending[index].due > tick then break end
    cancel_request(index)
    local player = game.get_player(index)
    if player and player.connected then EdgeSmog.update(player) end
  end
  if not q.first then storage.edge_smog_requests = nil end
end

-- Only moving opacity levels are serviced between polls; never sample pollution here.
function EdgeSmog.animate(tick)
  local active = storage.edge_smog_fades
  if not active then return end
  for index in pairs(active) do
    local state, player = get_state(index), game.get_player(index)
    if not state or not player or not player.connected then EdgeSmog.remove(index)
    elseif not eligible(player) or player.surface.index ~= state.surface then EdgeSmog.hide(index)
    else
      local pending = false
      for i = 1, #bands do
        local band = state.strips[i]
        if band and band.from ~= band.target then
          local alpha = alpha_at(band, tick)
          display(player, i, band, alpha)
          if alpha == band.target then band.from = alpha else pending = true end
        end
      end
      if not pending then active[index] = nil end
    end
  end
  if not next(active) then storage.edge_smog_fades = nil end
end

return EdgeSmog
