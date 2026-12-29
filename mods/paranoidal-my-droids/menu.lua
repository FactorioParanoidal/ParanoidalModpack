local mod_gui = require("__core__/lualib/mod-gui")
local N = require("menu-names")
local C = require("field.shared")
local U = require("field.runtime.common")
local R = require("field.runtime.registry")
local Field = require("field.runtime.ui")
local Mo = require("mo.shared")
local MoView = require("mo.script.gui")
local Droid = require("mo.script.droid")
local Nanny = require("nane.script.nanny")
local NannyView = require("nane.script.gui")
local Nan = require("nane.shared")
local NanSandbox = require("nane.script.sandbox")

local M = {}
local function section(id, name)
  return {"", "[entity=" .. id .. "]  ", name}
end
local captions = {mo = section(Mo.bot, {"entity-name." .. Mo.bot}), nane = section(Nan.unit, {"entity-name." .. Nan.unit})}
for _, role in ipairs(C.roles) do captions[role] = section(C.role[role].body, U.label("role-" .. role)) end
local sprite = "item/" .. C.chassis
local function l(key) return {"my-droids." .. key} end

-- Research reveals instructions; a built station or retained cargo also keeps its section reachable.
-- A force's quest/ruin state does not confer another player's NAN-E section.
local function shared_sections(force)
  local technologies = force.technologies
  local function known(tech, dock)
    return (technologies[tech] and technologies[tech].researched) or force.get_entity_count(dock) > 0
  end
  local shared = {mo = known(Mo.technology, Mo.dock)}
  local index = force.index
  for _, record in pairs(R.state().slots) do
    if record.force == index then shared[record.role] = true end
  end
  for _, role in ipairs(C.roles) do
    local entry = C.role[role]
    if not shared[role] then shared[role] = known(entry.tech, entry.dock) end
  end
  return shared
end

local function sections(player, shared)
  shared = shared or shared_sections(player.force)
  local list = {}
  if shared.mo then list[#list + 1] = "mo" end
  if Nanny.known(player.index) then list[#list + 1] = "nane" end
  for _, role in ipairs(C.roles) do
    if shared[role] then list[#list + 1] = role end
  end
  return list
end

local function notify(player)
  local gu = remote.interfaces.GUI_Unifyer
  if gu and gu.window_changed then remote.call("GUI_Unifyer", "window_changed", player.index, N.mod) end
end

local first_research = {Mo.technology, Nan.tech.base, C.role.repair.tech}

local function force_button_state(force)
  local researched = false
  for _, name in ipairs(first_research) do
    local tech = force.technologies[name]
    if tech and tech.researched then researched = true; break end
  end
  if not researched then return false, false end

  if NanSandbox.force(force) then return true, false end
  if force.get_entity_count(Mo.bot) > 0 and Droid.has_pair(force, NanSandbox.surface) then return true, true end
  for _, record in pairs(R.state().slots) do
    if record.force == force.index and U.scope(record, record.body) and U.scope(record, record.dock)
        and not NanSandbox.surface(record.dock.surface) then
      return true, true
    end
  end
  return true, false
end

local function personal_droid(player)
  local data = Nanny.get(player.index)
  if not (data and Nanny.known(player.index) and NanSandbox.allowed(player, data)) then return false end
  -- A personally owned offline or booting body counts; an unclaimed discovered husk does not.
  return (U.valid(data.unit) and data.unit.force == player.force)
    or (U.valid(data.husk) and data.husk.force == player.force)
end

local function button(player, researched, shared_droid)
  local setting = player.mod_settings[N.button_setting]
  local visible = not not ((not setting or setting.value) and researched and (shared_droid or personal_droid(player)))
  local flow = mod_gui.get_button_flow(player)
  local current = flow[N.button]
  if not current then
    current = flow.add{type = "sprite-button", name = N.button, sprite = sprite,
      style = mod_gui.button_style, tooltip = l("title")}
    current.visible = visible
    notify(player)
  elseif current.visible ~= visible then
    current.visible = visible
  end
  return visible
end

function M.button(player)
  return button(player, force_button_state(player.force))
end

function M.refresh_buttons(players)
  local states = {}
  for _, player in pairs(players) do
    local force = player.force
    local state = states[force.index]
    if not state then
      state = {force_button_state(force)}
      states[force.index] = state
    end
    button(player, state[1], state[2])
  end
end

local function limits(player)
  local display, scale = player.display_resolution, player.display_scale
  if scale <= 0 or display.width <= 0 or display.height <= 0 then return 670, 480 end
  return math.max(290, math.min(670, math.floor(display.width / scale) - 44)),
    math.max(100, math.min(500, math.floor(display.height / scale) - 220))
end

local function find(list, key)
  for i, name in ipairs(list) do if name == key then return i end end
end

local function preferred(player)
  local selected = player.selected
  if not U.near(player, selected) then return end
  if selected.name == Mo.dock then return "mo", selected end
  if selected.name == Mo.bot then return "mo", Droid.station_of(selected) end
  if selected.name == Nan.unit or selected.name == Nan.husk then
    local data = Nanny.get(player.index)
    if data and (data.unit == selected or data.husk == selected) and NanSandbox.allowed(player, data) then
      return "nane", "nanny"
    end
  end
  return C.station[selected.name] or C.bodies[selected.name]
end

-- A valid frame can outlive its children. Do not dispatch into a partial or replaced window.
local function close_button(player, v)
  if not (v and U.valid(v.root) and v.root == player.gui.screen[N.root]) then return end
  local root = v.root
  local header = root.header
  return header and root.section and root.content and header.close
end

local function selected_dock(v)
  local stations = v.mo and v.mo.docks and U.valid(v.panel) and v.panel.stations
  if stations then return v.mo.docks[stations.selected_index] end
end

local function render(player, v, desired, page, shared)
  local list = sections(player, shared)
  local index = find(list, desired) or find(list, v.role) or 1
  local role = list[index]
  if role ~= desired then page = nil end -- a focus belongs to exactly one service
  local root = v.root
  local legacy = v.layout ~= N.layout
  local signature = table.concat(list, ",")
  if legacy or signature ~= v.signature or not v.sections then
    v.sections, v.signature = list, signature
    local items = {}
    for i, name in ipairs(list) do items[i] = captions[name] end
    root.section.items = items
    root.section.visible = #items > 0
  end
  if role and root.section.selected_index ~= index then root.section.selected_index = index end
  local old = R.state().views[player.index]
  if not legacy and U.valid(v.panel) and v.role == role and not page and
      (role ~= "mo" or v.mo and v.panel.directive) and (role ~= "nane" or NannyView.get(player)) and
      (not C.role[role] or old and old.root == v.panel and v.panel.body and v.panel.body.brief) then return end
  -- A local code update need not fire on_configuration_changed. Keep a safe
  -- selection, never an old confirmation, authorization tag or unsubmitted order.
  local tab
  if legacy and v.role == role and not page then
    if role == "mo" then page = selected_dock(v)
    elseif role == "nane" then
      -- Her outer pane is unchanged. Let show_page read the draft answers
      -- before clearing its children, just as on a normal resize.
      v.layout = N.layout
      if NannyView.get(player) then
        local width, height = limits(player)
        NannyView.resize(player, height, width - 24)
        return
      end
    elseif old and old.role == role then page, tab = old.key, old.tab end
  end
  v.role, v.mo, v.layout = role, nil, N.layout
  Field.detach(player.index)
  root.content.clear()
  local width, height = limits(player)
  if not role then
    local empty = root.content.add{type = "label", caption = l("empty")}
    empty.style.single_line = false
    empty.style.maximal_width = width - 24
    v.panel = empty
  elseif role == "mo" then
    v.mo = MoView.mount(player, root.content, width - 24, height, page)
    v.panel = v.mo.panel
  elseif role == "nane" then
    v.panel = NannyView.mount(player, root.content, height, width - 24, page)
  else
    v.panel = Field.mount(player, root.content, role, height, width - 24, page, tab)
  end
end

function M.close(player)
  local index = player.index
  storage.droid_menu[index] = nil
  Field.detach(index)
  local root = player.gui.screen[N.root]
  if root then
    root.destroy()
    notify(player)
  end
end

function M.reset()
  storage.droid_menu = storage.droid_menu or {}
  for _, player in pairs(game.players) do M.close(player) end
  M.refresh_buttons(game.players)
end

function M.open(player, role, page)
  if not role then role, page = preferred(player) end
  if role == "nane" and not Nanny.known(player.index) then return false end
  local v = storage.droid_menu[player.index]
  if close_button(player, v) then
    render(player, v, role, page)
    return true
  end
  M.close(player)
  local root = player.gui.screen.add{type = "frame", name = N.root, direction = "vertical"}
  local width = limits(player)
  root.style.width = width
  local header = root.add{type = "flow", name = "header", direction = "horizontal"}
  header.style.vertical_align = "center"
  header.add{type = "label", style = "frame_title", caption = l("title"), ignored_by_interaction = true}
  local drag = header.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.drag_target = root
  header.add{type = "sprite-button", name = "close", sprite = "utility/close", style = "frame_action_button", tooltip = l("close")}
  root.add{type = "drop-down", name = "section", tooltip = l("section")}.style.horizontally_stretchable = true
  root.add{type = "flow", name = "content", direction = "vertical"}.style.horizontally_stretchable = true
  v = {root = root}
  storage.droid_menu[player.index] = v
  render(player, v, role, page)
  root.force_auto_center()
  player.opened = root
  notify(player)
  return true
end

function M.toggle(player)
  if close_button(player, storage.droid_menu[player.index]) then M.close(player) else M.open(player) end
end

function M.resize(event)
  local v = storage.droid_menu[event.player_index]
  local player = v and game.get_player(event.player_index)
  if not player then return end
  if not close_button(player, v) then M.close(player); return end
  local width, height = limits(player)
  v.root.style.width = width
  if v.layout ~= N.layout then render(player, v, v.role)
  elseif not U.valid(v.panel) or v.mo or not v.role then
    local dock = selected_dock(v)
    v.panel = nil
    render(player, v, v.role, dock)
  elseif v.role == "nane" then NannyView.resize(player, height, width - 24)
  elseif v.panel.body and v.panel.body.brief then Field.resize(player.index, height, width - 24)
  else render(player, v) end
  v.root.force_auto_center()
end

function M.click(event)
  local el = event.element
  if not (el and el.valid) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  if el.name == N.button and el.get_mod() == N.mod then
    if M.button(player) then M.toggle(player) end
    return
  end
  local v = storage.droid_menu[player.index]
  if not v then return end
  local close = close_button(player, v)
  if not close then M.close(player); return end
  if el == close then M.close(player)
  elseif v.layout ~= N.layout then render(player, v, v.role)
  elseif U.valid(v.panel) then
    if v.role == "nane" then NannyView.on_click(event)
    elseif C.role[v.role] then Field.click(event) end
  end
end

function M.selection(event)
  local v = storage.droid_menu[event.player_index]
  local player = v and game.get_player(event.player_index)
  if not (player and U.valid(event.element)) then return end
  if not close_button(player, v) then M.close(player); return end
  if v.layout ~= N.layout then render(player, v, v.role)
  elseif event.element == v.root.section then
    render(player, v, v.sections[event.element.selected_index])
  elseif U.valid(v.panel) then
    if v.role == "nane" then NannyView.selection(event)
    elseif v.mo then
      MoView.selection(player, v.mo, event.element)
    elseif C.role[v.role] then Field.selection(event) end
  end
end

function M.closed(event)
  local v = storage.droid_menu[event.player_index]
  if v and event.element == v.root then
    local player = game.get_player(event.player_index)
    if player then M.close(player) end
  end
end

function M.dismiss(event)
  local player = game.get_player(event.player_index)
  if player then M.close(player) end
end

function M.remove(index)
  storage.droid_menu[index] = nil
  local marks = R.state().markers
  if marks then marks[index] = nil end
  Field.detach(index)
end

function M.tick()
  if not next(storage.droid_menu) and not next(R.state().views) then return end
  local shared = {}
  for index, v in pairs(storage.droid_menu) do
    local player = game.get_player(index)
    if not player then M.remove(index)
    elseif not (player.connected and close_button(player, v)) then M.close(player)
    else
      local force = player.force
      local visible = shared[force.index] or shared_sections(force)
      shared[force.index] = visible
      render(player, v, nil, nil, visible)
      if v.mo then
        if game.tick % 120 == 0 then MoView.refresh(player, v.mo) else MoView.paint(player, v.mo) end
      end
    end
  end
  Field.tick()
end

return M
