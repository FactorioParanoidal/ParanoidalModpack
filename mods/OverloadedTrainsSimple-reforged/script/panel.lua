-- Only open panels are serviced. Keep widget identity (and the user's current
-- train window) while cargo, direction or the train number changes underneath.
local M = {}
local PANEL = "otsr_panel"
local PERIOD = 30
local describe, curve_text
local refresh
local ticking = false

local function sync()
  local wanted = storage.otsr_viewers ~= nil and next(storage.otsr_viewers) ~= nil
  if wanted ~= ticking then
    ticking = wanted
    script.on_nth_tick(PERIOD, wanted and refresh or nil)
  end
end

local function place(player, frame)
  local scale, resolution = player.display_scale, player.display_resolution
  local available = math.floor(resolution.width / scale)
  local width = math.min(340, math.max(180, available - 16))
  frame.style.width = width
  frame.location = {
    x = math.floor(math.max(0, math.min(452, available - width - 8)) * scale + 0.5),
    y = math.floor(40 * scale + 0.5),
  }
end

local function panel(player)
  local frame = player.gui.screen[PANEL]
  if frame and not (frame.cargo and frame.mass and frame.factor and frame.overload and frame.curve) then
    frame.destroy(); frame = nil
  end
  if not frame then
    frame = player.gui.screen.add({type = "frame", name = PANEL, caption = {"otsr.panel-title"}, direction = "vertical"})
    for _, key in ipairs({"cargo", "mass", "factor", "overload", "curve"}) do
      local label = frame.add({type = "label", name = key, style = key == "overload" and "bold_red_label" or "label"})
      label.style.single_line = false
      label.style.horizontally_stretchable = true
    end
  end
  place(player, frame)
  return frame
end

local function draw(frame, info)
  -- Cache the displayed values, not the physical load. Changes below the
  -- panel's rounding threshold still feed the controller and remote API.
  local values = info.panel_values
  if not values then
    values = {id = info.train_id, slots = string.format("%.1f", info.slots), fluid = string.format("%.0f", info.fluid),
      mass = string.format("%.0f", info.mass), weight = string.format("%.0f", info.weight),
      factor = string.format("%.0f", info.factor * 100),
      overload = info.overloaded and string.format("%.1f", info.raw_factor * 100) or false,
      curve = info.curve_limit_kmh and string.format("%.0f", info.curve_limit_kmh) or false}
    info.panel_values = values
  end
  local old, changed = frame.tags, false
  if old.id ~= values.id then frame.caption = {"otsr.panel-train", values.id}; changed = true end
  if old.slots ~= values.slots or old.fluid ~= values.fluid then
    frame.cargo.caption = {"otsr.panel-cargo", values.slots, values.fluid}; changed = true
  end
  if old.mass ~= values.mass or old.weight ~= values.weight then
    frame.mass.caption = {"otsr.panel-mass", values.mass, values.weight}; changed = true
  end
  if old.factor ~= values.factor then frame.factor.caption = {"otsr.panel-factor", values.factor}; changed = true end
  if old.overload ~= values.overload then
    if values.overload then frame.overload.caption = {"otsr.panel-limited", values.overload} end
    frame.overload.visible = info.overloaded
    changed = true
  end
  if old.curve ~= values.curve then frame.curve.caption = curve_text(info); changed = true end
  if changed then frame.tags = values end
  if not frame.visible then frame.visible = true end
end

local function close(event)
  local index = event.player_index
  if storage.otsr_viewers then storage.otsr_viewers[index] = nil end
  local player = game.get_player(index)
  local frame = player and player.gui.screen[PANEL]
  if frame then frame.visible = false end
  sync()
end

local function open(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local old = player.gui.relative[PANEL]
  if old then old.destroy() end
  local entity = player.connected and player.opened_gui_type == defines.gui_type.entity and player.opened
  local train = entity and entity.valid and entity.train
  if not (train and train.valid) then return close(event) end
  storage.otsr_viewers = storage.otsr_viewers or {}
  storage.otsr_viewers[event.player_index] = true
  draw(panel(player), describe(train))
  sync()
end

local function resize(event)
  local player = game.get_player(event.player_index)
  local frame = player and player.gui.screen[PANEL]
  if frame and frame.visible then place(player, frame) end
end

refresh = function()
  local cache = {}
  for index in pairs(storage.otsr_viewers) do
    local player = game.get_player(index)
    local entity = player and player.connected and player.opened_gui_type == defines.gui_type.entity and player.opened
    local train = entity and entity.valid and entity.train
    local frame = player and player.gui.screen[PANEL]
    if not (train and train.valid and frame and frame.visible and frame.cargo) then
      storage.otsr_viewers[index] = nil
      if frame then frame.visible = false end
    else
      local id = train.id
      local info = cache[id] or describe(train)
      cache[id] = info
      draw(frame, info)
    end
  end
  sync()
end

function M.install(inspect, curve, forget_recipient)
  describe, curve_text = inspect, curve
  script.on_event({defines.events.on_gui_opened, defines.events.on_player_joined_game}, open)
  script.on_event(defines.events.on_gui_closed, function(event)
    -- An MU handoff can already have opened a different locomotive by the
    -- time this close arrives. Never hide that replacement's live panel.
    local player = game.get_player(event.player_index)
    local current = player and player.opened_gui_type == defines.gui_type.entity and player.opened
    if current and current.valid and current ~= event.entity and current.train then open(event) else close(event) end
  end)
  script.on_event({defines.events.on_player_died, defines.events.on_player_left_game,
                   defines.events.on_player_controller_changed}, close)
  script.on_event(defines.events.on_player_changed_force, function(event)
    close(event)
    forget_recipient(event)
  end)
  script.on_event(defines.events.on_player_removed, function(event)
    if storage.otsr_viewers then storage.otsr_viewers[event.player_index] = nil end
    sync()
  end)
  script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed}, resize)
end

M.on_load = sync

function M.rebuild()
  storage.otsr_viewers = {}
  for _, player in pairs(game.players) do
    local entity = player.connected and player.opened_gui_type == defines.gui_type.entity and player.opened
    if (entity and entity.valid and entity.train) or player.gui.screen[PANEL] or player.gui.relative[PANEL] then
      open({player_index = player.index, entity = entity})
    end
  end
  sync()
end

return M
