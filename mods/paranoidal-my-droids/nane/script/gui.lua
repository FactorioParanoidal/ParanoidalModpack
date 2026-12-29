-- NAN-E's pages from Informatron, embedded in the common droid menu.
local menu = require("menu-names")
local shared = require("nane.shared")
local state = require("nane.script.state")
local story = require("nane.script.story")
local memory = require("nane.script.memory")
local errands = require("nane.script.errands")
local Dispatch = require("nane.script.dispatch")
local abilities = require("nane.script.abilities")
local sandbox = require("nane.script.sandbox")

local gui = {}

local PANEL = "my-droids-nane"
local T = shared.tech

local pages = {"nanny", "memory", "case", "summary", "journal", "help"}

-- Help: own mods of the build she knows, in this order (shown only when active).
local help_mods =
{
  "zzzparanoidal-start-bnl", menu.mod, "ic-more-qualities", "paranoidal-robot-attrition", "paranoidal-rain",
  "paranoidal-ruins", "paranoidal-CodexRPG", "paranoidal-achievements", "paranoidal-tech-tree", "paranoidal-power-districts",
  "paranoidal-flammable-fluids", "paranoidal-true-nukes", "paranoidal-stack-sizes", "paranoidal-tank-platoon",
  "paranoidal-vehicle-physics", "paranoidal-lighting", "paranoidal-deep-storage", "paranoidal-autofill",
  "paranoidal-picker-tools", "paranoidal-upgrade-tech", "paranoidal-sound", "paranoidal-decoration-cleanup",
  "paranoidal-petrochem", "paranoidal-clowns"
}

local ability_list =
{
  {T.lamp}, {T.trail}, {T.vacuum}, {T.umbrella, rain = true}, {T.defib}
}

local view = function(player)
  local v = state.s.gui[player.index]
  if not v then
    v = {page = "nanny"}
    state.s.gui[player.index] = v
  end
  return v
end

gui.get = function(player)
  local window = storage.droid_menu[player.index]
  if not window or window.layout ~= menu.layout or window.role ~= "nane" then return end
  local root = player.gui.screen[menu.root]
  local content = root and root.content
  local panel = content and content[PANEL]
  if panel and panel == window.panel and panel.titlebar and panel.titlebar.time and panel.titlebar.story_pages
      and panel.body and panel.body.page and panel.body.page.pane then return panel end
end

local game_time = function(tick)
  local seconds = math.floor(tick / 60)
  local days = math.floor(seconds / 86400)
  local hours = math.floor(seconds / 3600) % 24
  local mins = math.floor(seconds / 60) % 60
  local secs = seconds % 60
  return {"nan-e-gui.game-time", days, string.format("%02d", hours), string.format("%02d", mins), string.format("%02d", secs)}
end

local text = function(parent, caption, style, colour)
  local label = parent.add{type = "label", caption = caption, style = style}
  label.style.single_line = false
  label.style.maximal_width = parent.style.maximal_width
  if colour then
    label.style.font_color = colour
  end
  return label
end

local heading = function(parent, caption)
  local label = parent.add{type = "label", caption = caption, style = "heading_2_label"}
  label.style.top_margin = 8
  return label
end

-- ---------------------------------------------------------------- pages

local builders = {}

local function physical(player)
  return player.controller_type == defines.controllers.character and sandbox.character(player) ~= nil
end

local function can_direct(player, data)
  return physical(player) and data.status == "active" and data.unit and data.unit.valid and
    data.unit.force == player.force and data.unit.surface == player.physical_surface
end

local function nanny_status(player, data)
  local active = data and data.status == "active" and data.unit and data.unit.valid or false
  local entity = data and (active and data.unit or data.husk)
  if entity and not entity.valid then entity = nil end
  local task = active and (data.away_since and "task-wait" or data.task and "task-" .. data.task.kind or "task-follow")
  local quiet = active and data.quiet_until and game.tick < data.quiet_until or false
  return {active = active, entity = entity, status = data and data.status, task = task, quiet = quiet,
    direct = active and can_direct(player, data), met = data and data.met, abilities = {}}
end

-- Reuse the life of her actual speech bubble, including a line cut short by
-- another one. The menu never keeps its own expression timer.
local function expression(data, active)
  if not active then return "sleepy" end
  local bubble = data.bubble and data.bubble[1]
  local last = data.journal[#data.journal]
  return bubble and bubble.valid and last and last[3] or "neutral"
end

local function paint_report(player, data, panel)
  if not panel.report then return end
  local note = data and data.service_note
  if note and note.force and (player.force ~= note.force or player.physical_surface ~= note.surface) then note = nil end
  if note ~= panel.shown_note then
    panel.shown_note = note
    panel.report.caption = note and note.caption or {"nan-e-gui.service-tip"}
  end
  local show = Dispatch.focus(player, note) ~= nil
  if panel.locate.visible ~= show then panel.locate.visible = show end
end

local function paint_nanny(player, data, old)
  if not (old and old.anchor.valid and old.portrait and old.portrait.valid) then return false end
  local now = nanny_status(player, data)
  if old.status ~= now.status or old.met ~= now.met or old.active ~= now.active or old.direct ~= now.direct
      or old.entity ~= now.entity then return false end
  local mood = expression(data, now.active)
  if old.mood ~= mood then old.mood = mood; old.portrait.sprite = shared.sprite.portrait .. mood end
  paint_report(player, data, old)
  if old.bar then
    if not (now.entity and old.bar.valid and old.health.valid) then return false end
    local ratio = now.entity.health / now.entity.max_health
    if old.bar.value ~= ratio then
      old.bar.value = ratio
      old.health.caption = {"nan-e-gui.health", math.floor(ratio * 100 + 0.5)}
    end
  end
  if old.task ~= now.task and old.task_label then
    old.task = now.task
    old.task_label.caption = {"nan-e-gui.task", {"nan-e-gui." .. now.task}}
  end
  if old.quiet ~= now.quiet and old.quiet_button then
    old.quiet = now.quiet
    old.quiet_button.caption = {now.quiet and "nan-e-gui.quiet-off" or "nan-e-gui.quiet"}
  end
  for name, ready in pairs(old.abilities) do
    if ready ~= abilities.researched(player.force, name) then return false end
  end
  return true
end

builders.nanny = function(parent, player)
  local data = state.s.players[player.index]
  local current = nanny_status(player, data)
  current.anchor = parent
  view(player).nanny = current
  local compact = parent.style.maximal_width < 410
  local row = parent.add{type = "flow", direction = compact and "vertical" or "horizontal"}
  row.style.horizontal_spacing = 12
  local active = current.active
  current.mood = expression(data, active)
  current.portrait = row.add{type = "sprite", sprite = shared.sprite.portrait .. current.mood, resize_to_sprite = false}
  current.portrait.style.size = compact and 88 or 128
  local info = row.add{type = "flow", direction = "vertical"}
  info.style.vertical_spacing = 6
  info.style.maximal_width = math.max(140, parent.style.maximal_width - (compact and 32 or 172))
  if not data or (data.status ~= "active" and not (data.husk and data.husk.valid)) then
    text(info, {"nan-e-gui.no-nanny"})
  else
    local status = data.status == "active" and "status-active" or (data.status == "boot" and "status-boot" or "status-offline")
    text(info, {"nan-e-gui.status", {"nan-e-gui." .. status}}, "bold_label")
    local entity = current.entity
    if entity then
      local ratio = entity.health / entity.max_health
      current.health = text(info, {"nan-e-gui.health", math.floor(ratio * 100 + 0.5)})
      current.bar = info.add{type = "progressbar", value = ratio}
      current.bar.style.horizontally_stretchable = true
    end
    if active then
      current.task_label = text(info, {"nan-e-gui.task", {"nan-e-gui." .. current.task}})
      if current.direct then
        local buttons = info.add{type = "flow", direction = "vertical"}
        buttons.style.top_margin = 8
        buttons.add{type = "button", caption = {"nan-e-gui.call"}, tooltip = {"nan-e-gui.call-tooltip"}, tags = {nan_e = "call"}}
        current.quiet_button = buttons.add{type = "button", caption = {current.quiet and "nan-e-gui.quiet-off" or "nan-e-gui.quiet"},
          tooltip = {"nan-e-gui.quiet-tooltip"}, tags = {nan_e = "quiet"}}
        buttons.add{type = "button", caption = {"nan-e-gui.talk"}, tags = {nan_e = "talk"}}
      else
        text(info, {"my-droids.nane-local"})
      end
    end
  end
  if current.direct then
    parent.add{type = "line"}
    parent.add{type = "button", caption = {"nan-e-gui.service"}, tooltip = {"nan-e-gui.service-help"},
      tags = {nan_e = "service"}}
    current.report = text(parent, {"nan-e-gui.service-tip"})
    current.locate = parent.add{type = "button", caption = {"nan-e-gui.service-open"}, tags = {nan_e = "show-service"}}
    paint_report(player, data, current)
  end
  heading(parent, {"nan-e-gui.abilities"})
  local table_ = parent.add{type = "table", column_count = compact and 2 or 3}
  table_.style.horizontal_spacing = 12
  table_.style.vertical_spacing = 4
  for _, entry in ipairs(ability_list) do
    local name = entry[1]
    if prototypes.technology[name] then
      table_.add{type = "sprite", sprite = "technology/" .. name, resize_to_sprite = false}.style.size = 32
      local cell = compact and table_.add{type = "flow", direction = "vertical"} or table_
      local title = cell.add{type = "label", caption = {"technology-name." .. name}, tooltip = {"technology-description." .. name}}
      title.style.single_line = false
      title.style.maximal_width = parent.style.maximal_width - (compact and 88 or 212)
      local ready = abilities.researched(player.force, name)
      current.abilities[name] = ready
      local label = cell.add{type = "label", caption = {ready and "nan-e-gui.ability-ready" or "nan-e-gui.ability-locked"}}
      label.style.font_color = ready and {0.55, 1, 0.55} or {0.7, 0.7, 0.7}
    end
  end
end

local function progress(job)
  return math.max(0, math.min(1, 1 - (job.done - game.tick) / math.max(1, job.total)))
end

builders.memory = function(parent, player)
  local force = player.force
  local f = memory.force_data(force)
  text(parent, {"nan-e-gui.memory-intro"})
  local row = parent.add{type = "flow", direction = "horizontal"}
  row.style.vertical_align = "center"
  row.style.horizontal_spacing = 12
  local cards = memory.count_any(player, shared.card)
  local v = view(player)
  v.card_count = cards
  v.card_label = row.add{type = "label", caption = {"nan-e-gui.cards", cards}}
  row.add{type = "label", caption = {"nan-e-gui.fragments", f.count, story.total}}
  local job = f.decrypting
  if job then
    local left = math.max(0, math.ceil((job.done - game.tick) / 60))
    text(parent, {"nan-e-gui.decrypting", left}).name = "nan-e-decrypt-text"
    local bar = parent.add{type = "progressbar", name = "nan-e-decrypt-bar", value = progress(job)}
    bar.style.horizontally_stretchable = true
  else
    local item, count = memory.price(force)
    local price = item and ("[item=" .. item .. "] × " .. count) or ""
    local button = parent.add{type = "button", name = "nan-e-decrypt", style = "confirm_button", caption = {"nan-e-gui.decrypt"},
      tooltip = {"nan-e-gui.decrypt-tooltip", price, settings.global[shared.settings.decode].value}, tags = {nan_e = "decrypt"}}
    button.enabled = cards > 0 and not not physical(player)
    if f.count >= story.total then
      text(parent, {"nan-e-gui.decrypt-done-all"}, nil, {0.8, 0.8, 0.8})
    end
  end
  for index, chapter in ipairs(story.chapters) do
    local done = 0
    for _, id in ipairs(chapter.fragments) do
      if f.fragments[id] then
        done = done + 1
      end
    end
    heading(parent, {"", index, ". ", {"nan-e-memory." .. chapter.title}, "  ", {"nan-e-gui.chapter-progress", done, #chapter.fragments}})
    local tech = chapter.tech and force.technologies[chapter.tech]
    if tech and not tech.researched then
      text(parent, {"nan-e-gui.chapter-locked", "[technology=" .. chapter.tech .. "]"}, nil, {0.8, 0.6, 0.5})
    end
    for _, id in ipairs(chapter.fragments) do
      if f.fragments[id] then
        local label
        if story.fragment[id].bnl then
          label = text(parent, {"", "[", {"nan-e-memory.bnl-restored"}, "] ", {"nan-e-memory." .. id}}, nil, {0.95, 0.85, 0.85})
        else
          label = text(parent, {"nan-e-memory." .. id})
        end
        label.name = "nan-e-fragment-" .. id
      else
        text(parent, {"nan-e-gui.fragment-unknown"}, nil, {0.45, 0.45, 0.45})
      end
    end
  end
end

local function paint_answer(row, locked_until, can_answer)
  local left = math.max(0, math.ceil(((locked_until or 0) - game.tick) / 60))
  if row.left ~= left then
    row.left = left
    row.button.tooltip = left > 0 and {"nan-e-gui.case-wait", left} or {"nan-e-gui.case-choose"}
  end
  local enabled = left == 0 and can_answer
  if row.button.enabled ~= enabled then row.button.enabled = enabled end
end

builders.case = function(parent, player, choices)
  local force = player.force
  local f = memory.force_data(force)
  local v = view(player)
  v.answers, v.answer_force = {}, force
  v.recovered_letter = memory.can_read_recovered(f)
  local can_answer = physical(player)
  text(parent, {"nan-e-case.intro"})
  for _, q in ipairs(story.question_order) do
    local question = story.questions[q]
    heading(parent, {"nan-e-case." .. q}).name = "nan-e-question-" .. q
    if f.solved[q] and not (q == "q5" and memory.unissued(f)) then
      text(parent, {"nan-e-gui.case-solved", {"nan-e-case." .. q .. "-o" .. question.answer}}, "bold_label", {0.55, 1, 0.55})
      text(parent, {"nan-e-case." .. q .. "-truth"})
    elseif not memory.question_open(force, q) then
      text(parent, {"nan-e-gui.case-closed-q", {"nan-e-memory." .. story.chapters[question.chapter].title}}, nil, {0.7, 0.7, 0.7})
    else
      local items = {}
      for i = 1, question.options do
        items[i] = {"nan-e-case." .. q .. "-o" .. i}
      end
      local row = parent.add{type = "flow", direction = "vertical"}
      local dropdown = row.add{type = "drop-down", name = "nan-e-case-" .. q, items = items}
      if choices and choices[q] and choices[q] <= question.options then dropdown.selected_index = choices[q] end
      dropdown.style.maximal_width = math.min(460, parent.style.maximal_width - 20)
      local button = row.add{type = "button", caption = {"nan-e-gui.case-present"}, tags = {nan_e = "answer", q = q}}
      local answer = {button = button, dropdown = dropdown}
      v.answers[q] = answer
      paint_answer(answer, f.locked[q], can_answer)
    end
  end
  if f.solved.q5 then
    heading(parent, {"nan-e-case.epilogue-title"})
    if f.epilogue then
      text(parent, {"nan-e-case.epilogue"})
    elseif v.recovered_letter then
      text(parent, {"nan-e-gui.epilogue-recovery-hint"})
      parent.add{type = "button", name = "nan-e-read-letter", caption = {"nan-e-gui.epilogue-recover"},
        tags = {nan_e = "read-letter"}, enabled = can_answer}
    else
      text(parent, {"nan-e-gui.epilogue-locked"}, nil, {0.7, 0.7, 0.7})
    end
  end
end

local daytime = function(surface)
  local d = surface.darkness
  if d > 0.6 then return "daytime-night" end
  if d > 0.2 then return "daytime-dusk" end
  return "daytime-day"
end

local function paint_summary(player, rows)
  local function line(key, value, caption, second)
    local row = rows[key]
    local visible = value ~= nil
    if row.visible ~= visible then row.visible = visible; row.label.visible = visible end
    if visible and (row.value ~= value or row.second ~= second) then
      row.value, row.second, row.label.caption = value, second, caption
    end
  end
  local surface, position = player.physical_surface, player.physical_position
  local day = daytime(surface)
  line("time", game.tick, {"nan-e-gui.summary-time", game_time(game.tick)})
  line("day", day, {"nan-e-gui.summary-daytime", {"nan-e-gui." .. day}})
  local enemy = game.forces.enemy
  local evo = enemy and string.format("%.1f", enemy.get_evolution_factor(surface) * 100)
  line("evo", evo, {"nan-e-gui.summary-evolution", evo})
  local pol = string.format("%.0f", surface.get_pollution(position))
  line("pol", pol, {"nan-e-gui.summary-pollution", pol})
  local research = player.force.current_research
  local name = research and research.name
  local pct = name and string.format("%.0f", player.force.research_progress * 100)
  line("research", name or false, name and {"nan-e-gui.summary-research", "[technology=" .. name .. "]", pct} or {"nan-e-gui.summary-noresearch"}, pct)
  local rain = remote.interfaces["paranoidal-rain"]
  local stage = rain and rain.stage and remote.call("paranoidal-rain", "stage", surface.index)
  local ticks = stage and rain.time_left and remote.call("paranoidal-rain", "time_left", surface.index)
  local left = ticks and math.ceil(ticks / 3600) or "?"
  line("rain", stage or nil, stage and {"nan-e-gui.summary-rain", {"nan-e-gui.rain-" .. stage}, left}, left)
  local data = state.s.players[player.index]
  local scan = data and data.scan
  local nonempty = scan and next(scan.counts)
  local age = nonempty and math.floor((game.tick - scan.tick) / 3600)
  line("never", not scan or nil, {"nan-e-gui.summary-debt-never"})
  line("none", scan and not nonempty or nil, {"nan-e-gui.summary-debt-none"})
  line("debt", age, {"nan-e-gui.summary-debt", age})
  for _, key in ipairs(errands.debt_keys) do
    local count = scan and scan.counts[key]
    line(key, count, {"", "• ", {"nan-e-gui.debt-" .. key}, ": ", count})
  end
  local solved = memory.solved_count(player.force)
  line("story", solved, {"nan-e-gui.summary-story", solved})
end

builders.summary = function(parent, player)
  local rows = {}
  view(player).summary = rows
  local function add(key, style, colour) rows[key] = {label = text(parent, "", style, colour)} end
  for _, key in ipairs{"time", "day", "evo", "pol", "research", "rain"} do add(key) end
  add("never", nil, {0.7, 0.7, 0.7}); add("none"); add("debt", "bold_label")
  for _, key in ipairs(errands.debt_keys) do add(key) end
  add("story")
  paint_summary(player, rows)
end

builders.journal = function(parent, player)
  local data = state.s.players[player.index]
  local journal = data and data.journal
  if not journal or #journal == 0 then
    text(parent, {"nan-e-gui.journal-empty"}, nil, {0.7, 0.7, 0.7})
    return
  end
  for i = #journal, 1, -1 do
    local entry = journal[i]
    local seconds = math.floor(entry[1] / 60)
    local stamp = string.format("[%d:%02d:%02d] ", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
    text(parent, {"", stamp, entry[2]})
  end
end

builders.help = function(parent, player)
  text(parent, {script.active_mods["paranoidal-CodexRPG"] and "nan-e-gui.help-intro" or "nan-e-gui.help-intro-nocodex"})
  for _, name in ipairs(help_mods) do
    if script.active_mods[name] then
      heading(parent, {"?", {"mod-name." .. name}, name})
      text(parent, {"?", {"mod-description." .. name}, ""})
      text(parent, {"nan-e-gui.help-nanny", {"nan-e-help." .. name}}, "semibold_label", {1, 0.82, 0.9})
    end
  end
end

-- ---------------------------------------------------------------- window

local show_page = function(player, root)
  local v = view(player)
  local data = state.s.players[player.index]
  v.suspended = not sandbox.allowed(player, data)
  local choices
  if v.page == "case" and not v.suspended and v.answers and v.answer_force == player.force then
    choices = {}
    for q, row in pairs(v.answers) do
      local dropdown = row.dropdown
      if dropdown and dropdown.valid and dropdown.selected_index > 0 then choices[q] = dropdown.selected_index end
    end
  end
  v.answers, v.answer_force, v.summary, v.card_label, v.nanny = nil, nil, nil, nil, nil
  local met = not v.suspended and data and data.met
  if not v.suspended and not (met and builders[v.page]) then v.page = "nanny" end
  local tabs = root.titlebar.story_pages
  tabs.visible = not not met
  for i, name in ipairs(pages) do if name == v.page then tabs.selected_index = i; break end end
  local pane = root.body.page.pane
  pane.clear()
  local content = pane.add{type = "flow", name = "content", direction = "vertical"}
  content.style.vertical_spacing = 6
  content.style.padding = 8
  content.style.maximal_width = pane.style.maximal_width
  if v.suspended then
    text(content, {"nan-e.sandbox-disabled"})
  elseif met or (data and data.status == "boot") then
    builders[v.page](content, player, choices)
  else
    text(content, {"my-droids.nane-found"})
  end
end

-- Rebuilds the page; focus: the name of an element of the page to scroll to (a fragment, a question).
gui.refresh = function(player, focus)
  local root = gui.get(player)
  if not root then return end
  show_page(player, root)
  root.titlebar.time.caption = game_time(game.tick)
  local pane = root.body.page.pane
  local target = focus and pane.content[focus]
  if target then
    pane.scroll_to_element(target, "top-third")
  end
end

function gui.mount(player, parent, height, width, page)
  if page and builders[page] then view(player).page = page end
  local root = parent.add{type = "flow", name = PANEL, direction = "vertical"}
  root.style.horizontally_stretchable = true
  local header = root.add{type = "flow", name = "titlebar", direction = "horizontal"}
  header.style.vertical_align = "center"
  local items = {}
  for i, name in ipairs(pages) do items[i] = {"nan-e-gui.page-" .. name} end
  header.add{type = "drop-down", name = "story_pages", items = items, selected_index = 1}.style.horizontally_stretchable = true
  header.add{type = "label", name = "time", caption = game_time(game.tick), tooltip = {"nan-e-gui.game-time-tooltip"},
    style = "semibold_label"}
  local body = root.add{type = "flow", name = "body", direction = "vertical"}
  local page_frame = body.add{type = "frame", name = "page", direction = "vertical", style = "inside_shallow_frame"}
  page_frame.style.horizontally_stretchable = true
  local pane = page_frame.add{type = "scroll-pane", name = "pane", style = "naked_scroll_pane", horizontal_scroll_policy = "never"}
  pane.style.maximal_height = height
  pane.style.maximal_width = width
  pane.style.horizontally_stretchable = true
  show_page(player, root)
  return root
end

function gui.resize(player, height, width)
  local root = gui.get(player)
  if not root then return end
  local pane = root.body.page.pane
  pane.style.maximal_height = height
  pane.style.maximal_width = width
  show_page(player, root)
end

function gui.selection(event)
  local player = game.get_player(event.player_index)
  local root = player and gui.get(player)
  local data = state.s.players[event.player_index]
  if not (root and data and data.met and sandbox.allowed(player, data) and root.titlebar.story_pages == event.element) then return end
  local page = pages[event.element.selected_index]
  if page then
    view(player).page = page
    gui.refresh(player)
  end
end

gui.on_click = function(event)
  local element = event.element
  if not (element and element.valid) then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local root = gui.get(player)
  local data = state.s.players[player.index]
  if not (root and data and data.met and physical(player) and sandbox.allowed(player, data)) then return end
  local node = element
  while node and node ~= root do node = node.parent end
  if not node then return end
  local tags = element.tags
  local action = tags.nan_e
  if action == "decrypt" then
    if not memory.start_decrypt(player) then gui.refresh(player) end
  elseif action == "answer" then
    local dropdown = element.parent["nan-e-case-" .. tags.q]
    local choice = dropdown and dropdown.selected_index or 0
    if choice > 0 then
      memory.answer(player, tags.q, choice)
      -- A state change already rebuilt the page via on_memory_changed.
      if element.valid then gui.refresh(player, "nan-e-question-" .. tags.q) end
    end
  elseif action == "read-letter" then
    if not memory.read_recovered(player) then gui.refresh(player) end
  elseif action == "show-service" and gui.on_action and can_direct(player, data) then
    if not gui.on_action(player, action) then gui.refresh(player) end
  elseif (action == "call" or action == "quiet" or action == "talk" or action == "service") and gui.on_action and can_direct(player, data) then
    local refusal = gui.on_action(player, action)
    if refusal then player.print{"nan-e-gui.service-" .. refusal} end
    if not paint_nanny(player, data, view(player).nanny) then gui.refresh(player) end
  end
end

-- Every 60 ticks: the clock, and the pages that change by themselves.
gui.on_second = function()
  for index, window in pairs(storage.droid_menu or {}) do
    local player = window.role == "nane" and game.get_player(index)
    local root = player and player.connected and gui.get(player)
    if root then
      root.titlebar.time.caption = game_time(game.tick)
      local v = view(player)
      local data = state.s.players[index]
      local suspended = not sandbox.allowed(player, data)
      if v.suspended ~= suspended then
        gui.refresh(player)
      elseif not suspended and v.page == "summary" and v.summary then
        paint_summary(player, v.summary)
      elseif not suspended and v.page == "nanny" and (game.tick % 180 < 60 or
          v.nanny and data and (v.nanny.mood ~= "neutral" and v.nanny.active or v.nanny.report and
            v.nanny.shown_note ~= data.service_note)) then
        if not paint_nanny(player, data, v.nanny) then gui.refresh(player) end
      elseif not suspended and v.page == "summary" then
        gui.refresh(player)
      elseif not suspended and v.page == "case" then
        local f = memory.force_data(player.force)
        if not v.answers or v.recovered_letter ~= memory.can_read_recovered(f) then
          gui.refresh(player)
        else
          local can_answer = physical(player)
          for q, row in pairs(v.answers) do
            if row.button.valid then paint_answer(row, f.locked[q], can_answer) end
          end
          local read = root.body.page.pane.content["nan-e-read-letter"]
          if read and read.enabled ~= can_answer then read.enabled = can_answer end
        end
      elseif not suspended and v.page == "memory" then
        -- Keep inventory and controls current without throwing the reader back to the top.
        local cards = memory.count_any(player, shared.card)
        if v.card_label and v.card_label.valid and cards ~= v.card_count then
          v.card_count, v.card_label.caption = cards, {"nan-e-gui.cards", cards}
        end
        local job = memory.force_data(player.force).decrypting
        local content = root.body.page.pane.content
        local button = content and content["nan-e-decrypt"]
        if not (v.card_label and v.card_label.valid) or (button ~= nil) == (job ~= nil) then gui.refresh(player)
        elseif button then
          local enabled = cards > 0 and physical(player)
          if button.enabled ~= enabled then button.enabled = enabled end
        elseif job and content and content["nan-e-decrypt-text"] then
          local left = math.max(0, math.ceil((job.done - game.tick) / 60))
          content["nan-e-decrypt-text"].caption = {"nan-e-gui.decrypting", left}
          content["nan-e-decrypt-bar"].value = progress(job)
        end
      end
    end
  end
end

-- Her journal and the team's memory changed: open windows on those pages follow.
gui.on_said = function(player)
  if not gui.get(player) then return end
  local v = view(player)
  if v.page == "journal" then gui.refresh(player)
  elseif v.page == "nanny" and not v.suspended and v.nanny then
    paint_nanny(player, state.s.players[player.index], v.nanny)
  end
end

gui.on_memory_changed = function(force, topic, actor, focus)
  for _, player in pairs(force.connected_players) do
    local root = gui.get(player)
    local v = root and view(player)
    local page = v and v.page
    if page == "memory" and topic ~= "case" then
      gui.refresh(player, player == actor and focus and ("nan-e-fragment-" .. focus))
    elseif page == "case" and topic ~= "reading" then
      gui.refresh(player, topic == "case" and player == actor and focus and ("nan-e-question-" .. focus))
    elseif page == "summary" and topic ~= "reading" then
      if v.summary then paint_summary(player, v.summary) else gui.refresh(player) end
    end
  end
end

return gui
