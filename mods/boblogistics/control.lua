local mod_gui = require("mod-gui")
local events = defines.events
local overhaul = settings.startup["bobmods-logistics-inserteroverhaul"].value
local adjustable = script.active_mods.bobinserters ~= nil
local standalone = overhaul and not adjustable
local long_technology = "bob-long-inserters-1"
local changed_position_event = script.generate_event_name()
local button, panel = "bob_logistics_inserter_button", "bob_logistics_inserter_gui"

local function root()
  local bob = storage.bobmods
  if not bob then bob = {}; storage.bobmods = bob end
  local state = bob.logistics
  if not state then state = {}; bob.logistics = state end
  if not state.blacklist then state.blacklist = {} end
  return state
end
local function preferences(index, state)
  state = state or root()
  local preset = state[index]
  if not preset then preset = {}; state[index] = preset end
  if preset.enabled == nil then preset.enabled = false end
  if preset.long_in == nil then preset.long_in = false end
  if preset.show == nil then preset.show = false end
  return preset
end
local function unlocked(player)
  if not standalone then return false end
  local tech = player.force.technologies[long_technology]
  return tech and tech.researched
end
local function ours(element)
  return element and element.valid and element.get_mod() == script.mod_name
end
local function remove(element)
  if ours(element) then element.destroy() end
end
local function show_options(player, preset)
  local left = player.gui.left
  local frame = left[panel]
  if frame and not ours(frame) then return end
  if not (preset.show and unlocked(player)) then
    if frame then frame.destroy() end
    return
  end
  if not frame then
    frame = left.add{type = "frame", name = panel, direction = "vertical"}
    frame.style.bottom_padding = 8
    frame.style.vertically_stretchable, frame.style.horizontally_stretchable = false, false
    frame.add{type = "table", name = "table", column_count = 1}
  end
  local grid = frame.table
  local function check(key, caption, value)
    local field = grid[key]
    if field then field.state = value; return field end
    return grid.add{type = "checkbox", name = key, state = value, caption = {caption}}
  end
  check("bob_logistics_inserter_enabled", "gui.bob-logistics-enabled", preset.enabled)
  check("bob_logistics_inserter_long_in", "gui.bob-logistics-long", preset.long_in).visible = preset.enabled
end
local function setup(player)
  local preset = preferences(player.index)
  local top = player.gui.top
  remove(top[panel])
  remove(top[button])
  if not unlocked(player) then
    local flow = top.mod_gui_button_flow or (top.mod_gui_top_frame and top.mod_gui_top_frame.mod_gui_inner_frame)
    if flow then remove(flow[button]) end
    remove(player.gui.left[panel])
    return
  end
  local flow = mod_gui.get_button_flow(player)
  if not flow[button] then
    flow.add{type = "sprite-button", name = button, tooltip = {"gui.bob-inserter-open-gui"},
      sprite = "item/fast-inserter", style = "mod_gui_button"}
  end
  show_options(player, preset)
end
local function initialize()
  root() -- also needed on an empty multiplayer map, before the first player joins
  for _, player in pairs(game.players) do setup(player) end
end
script.on_init(initialize)
script.on_configuration_changed(function()
  -- Plates runs the same global reset in its own, earlier configuration pass.
  if not script.active_mods.bobplates then
    for _, force in pairs(game.forces) do force.reset_technology_effects() end
  end
  initialize()
end)
script.on_event(events.on_player_removed, function(event) root()[event.player_index] = nil end)

local function axis(value, reach)
  return value > 0.1 and reach or value < -0.1 and -reach or 0
end
local function drop_axis(value, reach)
  local tile = value < 0 and math.ceil(value - 0.5) or math.floor(value + 0.5)
  local fraction = value - tile
  return axis(tile, reach) + (fraction > 0 and 0.2 or fraction < 0 and -0.2 or 0)
end
-- The small built-in editor is inactive when Adjustable Inserters is present.
-- Both hotkeys and presets must pass the same ownership and technology gate.
local function adjust(player, entity, toggle)
  if not (player and entity and entity.valid and player.force == entity.force) then return end
  local kind = entity.type
  local name = kind == "inserter" and entity.name or kind == "entity-ghost"
    and entity.ghost_type == "inserter" and entity.ghost_name
  if not name then return end
  local state = root()
  if state.blacklist[name] or not prototypes.entity[name].allow_custom_vectors then return end
  if toggle and (kind ~= "inserter" or not player.can_reach_entity(entity)) then return end
  local preset = preferences(player.index, state)
  if not (toggle or preset.enabled) or not unlocked(player) then return end
  local origin, pickup, drop = entity.position, entity.pickup_position, entity.drop_position
  local px, py = pickup.x - origin.x, pickup.y - origin.y
  local reach = preset.long_in and 2 or 1
  if toggle then reach = math.max(math.abs(px), math.abs(py)) > 1.1 and 1 or 2 end
  local before = {pickup_position = pickup, drop_position = drop}
  entity.drop_position = {x = origin.x + drop_axis(drop.x - origin.x, reach), y = origin.y + drop_axis(drop.y - origin.y, reach)}
  entity.pickup_position = {x = origin.x + axis(px, reach), y = origin.y + axis(py, reach)}
  if toggle then entity.direction = entity.direction end
  local after = {pickup_position = entity.pickup_position, drop_position = entity.drop_position}
  script.raise_event(changed_position_event, {entity = entity, original_positions = before, new_positions = after})
end

if standalone then
  script.on_event({events.on_player_created, events.on_player_joined_game, events.on_player_changed_force}, function(event)
    local player = game.get_player(event.player_index)
    if player then setup(player) end
  end)
  script.on_event({events.on_research_finished, events.on_research_reversed}, function(event)
    if event.research.name == long_technology then
      -- Joining already reconciles the saved panel with the force's current research.
      for _, player in pairs(event.research.force.connected_players) do setup(player) end
    end
  end)
  script.on_event("bob-inserter-long", function(event)
    local player = game.get_player(event.player_index)
    if player then adjust(player, player.selected, true) end
  end)
  script.on_event(events.on_gui_checked_state_changed, function(event)
    local element = event.element
    if not (element and element.valid) then return end
    local name = element.name
    if name ~= "bob_logistics_inserter_enabled" and name ~= "bob_logistics_inserter_long_in" then return end
    local player = game.get_player(event.player_index)
    local frame = player and player.gui.left[panel]
    if not (ours(frame) and ours(element) and element.parent == frame.table and unlocked(player)) then return end
    local preset = preferences(player.index)
    if name == "bob_logistics_inserter_enabled" then
      preset.enabled = element.state
      show_options(player, preset)
    elseif preset.enabled then preset.long_in = element.state end
  end)
  script.on_event(events.on_gui_click, function(event)
    local element = event.element
    if not (element and element.valid and element.name == button and ours(element)) then return end
    local player = game.get_player(event.player_index)
    if not (player and unlocked(player) and mod_gui.get_button_flow(player)[button] == element) then return end
    local preset = preferences(player.index)
    preset.show = not preset.show
    show_options(player, preset)
  end)
end

-- Only old blueprints still place the vanilla long-handed entity. Let the
-- engine fast-replace it (including wires), never mine or destroy it first.
local function replace_long(event)
  local old = event.entity
  if not (old and old.valid and old.type == "inserter" and old.name == "long-handed-inserter") then return end
  local target = prototypes.entity["bob-red-inserter"]
  if not target or target.type ~= "inserter" or old.held_stack.valid_for_read then return end
  local surface = old.surface
  local request = {name = target.name, position = old.position, force = old.force, direction = old.direction, quality = old.quality}
  if not surface.can_fast_replace(request) then return end
  local pickup, drop = old.pickup_position, old.drop_position
  local override, ratio = old.inserter_stack_size_override, old.get_health_ratio()
  request.fast_replace, request.spill = true, false
  local new = surface.create_entity(request)
  if not (new and new.valid) then return end
  if ratio and ratio > 0 and ratio < 1 and new.max_health then new.health = ratio * new.max_health end
  if override and override ~= new.inserter_stack_size_override then new.inserter_stack_size_override = override end
  if target.allow_custom_vectors and not root().blacklist[new.name] then
    new.drop_position, new.pickup_position = drop, pickup
    new.direction = new.direction
  end
  -- A previous Bob placement callback saw the old unit number. Notify the
  -- replacement after restoring vectors so its research guard sees the result.
  script.raise_script_built{entity = new}
end
if overhaul then
  local long_filter = {{filter = "name", name = "long-handed-inserter"}}
  script.on_event(events.on_robot_built_entity, replace_long, long_filter)
  if adjustable then script.on_event(events.on_built_entity, replace_long, long_filter)
  else
    script.on_event(events.on_built_entity, function(event)
      adjust(game.get_player(event.player_index), event.entity, false)
      replace_long(event) -- the synchronous position callback may invalidate it
    end, {{filter = "type", type = "inserter"}, {filter = "ghost_type", type = "inserter"}})
  end
end
remote.add_interface("boblogistics", {
  blacklist_inserter = function(name) root().blacklist[name] = true end,
  blacklist_inserters = function(names)
    local blacklist = root().blacklist
    for _, name in pairs(names) do blacklist[name] = true end
  end,
  get_changed_position_event_id = function() return changed_position_event end,
})
