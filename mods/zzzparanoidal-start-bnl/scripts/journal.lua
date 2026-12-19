-- BnL journal: every story message (flight log, letters, notes, reports) is kept here and shown
-- in a window opened by the BnL button (top left) or /bnl-journal. Entries are localised keys.
local mod_gui = require("mod-gui")
local util = require("scripts.util")
local events = require("scripts.events")
local M = {}

local BUTTON = "bnl_journal_button"
local FRAME = "bnl_journal"

local function state()
    return storage.bnl.journal
end

function M.init()
    storage.bnl.journal = storage.bnl.journal or {entries = {}}
end

function M.retire(index)
    local journal = storage.bnl and storage.bnl.journal
    if journal and journal.hint_given then journal.hint_given[index] = nil end
end

local function clock(tick)
    local s = math.floor(tick / 60)
    return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s / 60) % 60, s % 60)
end

-- The style of GUI Unifier when it is present (it restyles the button itself as well and highlights
-- it while the journal is open).
local function button_style(player)
    local setting = settings.get_player_settings(player)["gu_button_style_setting"]
    if setting and type(setting.value) == "string" and setting.value ~= "" then return setting.value end
    return mod_gui.button_style
end

local function button(player)
    local flow = mod_gui.get_button_flow(player)
    if flow[BUTTON] then return end
    local spec = {type = "sprite-button", name = BUTTON, sprite = "bnl-journal", tooltip = {"bnl.journal-button"}}
    spec.style = button_style(player)
    if not pcall(flow.add, spec) then
        spec.style = mod_gui.button_style
        flow.add(spec)
    end
end

-- Entries written by the company carry its seal.
local SEALED = {["distress-reply"] = true, ["insurance-start"] = true, ["insurance-end"] = true, ["insurance-cancelled"] = true}

local function sealed(entry)
    local key = type(entry.title) == "table" and entry.title[1] or ""
    key = key:gsub("^bnl%-journal%-title%.", "")
    return SEALED[key] or key:sub(1, 7) == "letter-"
end

-- Old journal entries store the rendered parameters, not the player index.
local function survivor_names(list)
    if type(list) ~= "table" or list[1] ~= "" then return list end
    if list[3] == " (" and list[5] == ")" and list[2] == "" then
        return {"", util.display_name(), list[3], list[4], list[5]}
    end
    if list[3] == ", " then
        local first, rest = survivor_names(list[2]), survivor_names(list[4])
        if first ~= list[2] or rest ~= list[4] then return {"", first, list[3], rest} end
    end
    return list
end

local function body_caption(body)
    if type(body) ~= "table" or type(body[1]) ~= "string" then return body end
    local key = body[1]:match("^bnl%-journal%-text%.(.+)$")
    if not key then return body end
    if key == "insurance-act" then
        local names = survivor_names(body[9])
        if names ~= body[9] then
            local copy = {table.unpack(body)}
            copy[9] = names
            return copy
        end
    elseif body[2] == "" and (key:match("^profession%-") or key:match("^safe%-open%-") or key == "expedition-note") then
        local copy = {table.unpack(body)}
        copy[2] = util.display_name()
        return copy
    end
    return body
end

-- Current goals of a player (scripts/goals.lua sets it): a list of captions, shown pinned on top.
M.goals = nil

local function fill(frame, player, lines)
    -- child lookup by name sees direct children only: frame > inner frame > scroll pane
    local inner = frame.bnl_journal_inner
    local list = inner and inner.bnl_journal_scroll
    if not list then return end
    -- Goal values change during the landing. History is append-only: leave
    -- existing rows (including the reader's scroll position) in place.
    local box = list.bnl_journal_goals
    if not box then
        list.clear() -- old journal layout, or a new window
        box = list.add({type = "frame", name = "bnl_journal_goals", style = "inside_deep_frame", direction = "vertical"})
        box.style.padding = 8
        box.style.horizontally_stretchable = true
    end
    lines = lines or (M.goals and player and M.goals(player))
    box.visible = lines ~= nil and lines[1] ~= nil
    box.clear()
    if box.visible then
        box.add({type = "label", caption = {"bnl.goal-title"}})
        for _, caption in ipairs(lines) do
            local label = box.add({type = "label", caption = caption})
            label.style.single_line = false
            label.style.maximal_width = 560
        end
    end
    local entries = state().entries
    local shown = list.tags.bnl_entries or 0
    if shown == #entries then return end
    for i = #entries, shown + 1, -1 do
        local entry = entries[i]
        local row = list.add({type = "flow", direction = "horizontal", index = 2 + #entries - i})
        row.style.top_margin = 6
        row.style.horizontal_spacing = 8
        local has_seal = sealed(entry)
        if has_seal then
            local seal = row.add({type = "sprite", sprite = "bnl-seal", resize_to_sprite = false})
            seal.style.width = 48
            seal.style.height = 48
            seal.style.stretch_image_to_widget_size = true
        end
        local text = row.add({type = "flow", direction = "vertical"})
        text.add({type = "label", caption = {"", "[font=default-bold]", clock(entry.tick), "  ", entry.title, "[/font]"}})
        local body = text.add({type = "label", caption = body_caption(entry.text)})
        body.style.single_line = false
        body.style.maximal_width = has_seal and 504 or 560
    end
    list.tags = {bnl_entries = #entries}
end

function M.open(player)
    local screen = player.gui.screen
    if screen[FRAME] then
        if screen[FRAME].bnl_journal_inner then
            fill(screen[FRAME], player)
            return
        end
        screen[FRAME].destroy() -- older layout without the named inner frame
    end
    local frame = screen.add({type = "frame", name = FRAME, direction = "vertical"})
    frame.auto_center = true
    local bar = frame.add({type = "flow", direction = "horizontal"})
    bar.drag_target = frame
    local logo = bar.add({type = "sprite", sprite = "bnl-logo-small", ignored_by_interaction = true})
    logo.style.right_margin = 4
    bar.add({type = "label", caption = {"bnl.journal-title"}, style = "frame_title", ignored_by_interaction = true})
    local drag = bar.add({type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true})
    drag.style.horizontally_stretchable = true
    drag.style.height = 24
    bar.add({type = "sprite-button", name = "bnl_journal_close", sprite = "utility/close", style = "frame_action_button",
        tooltip = {"gui.close-instruction"}})
    local inner = frame.add({type = "frame", name = "bnl_journal_inner", style = "inside_shallow_frame_with_padding",
        direction = "vertical"})
    local list = inner.add({type = "scroll-pane", name = "bnl_journal_scroll", direction = "vertical"})
    list.style.maximal_height = 560
    list.style.minimal_width = 600
    fill(frame, player)
    player.opened = frame
end

-- The goals changed: the button exists, an open journal shows them.
function M.refresh(player, lines)
    button(player)
    local frame = player.gui.screen[FRAME]
    if frame and frame.bnl_journal_inner then fill(frame, player, lines) end
end

function M.close(player)
    local frame = player.gui.screen[FRAME]
    if frame then frame.destroy() end
end

-- New entry: kept, announced in chat, open journals refreshed. Returns the entry.
function M.add(key, params, opts)
    local entry = {
        tick = game.tick,
        title = {"bnl-journal-title." .. key},
        text = {"bnl-journal-text." .. key, table.unpack(params or {})},
    }
    local entries = state().entries
    entries[#entries + 1] = entry
    if not (opts and opts.defer) then
        for _, player in pairs(game.connected_players) do
            if opts and opts.open then
                button(player)
                M.open(player)
            else
                M.refresh(player)
            end
        end
    end
    if not (opts and opts.silent) then
        local journal = state()
        journal.hint_given = journal.hint_given or {}
        for _, player in pairs(game.connected_players) do
            local key = journal.hint_given[player.index] and "bnl-notice.journal-new" or "bnl.journal-new"
            util.say({key, entry.title}, nil, player)
            journal.hint_given[player.index] = true
        end
    end
    return entry
end

local function on_click(event)
    local element = event.element
    if not (element and element.valid) or (element.name ~= BUTTON and element.name ~= "bnl_journal_close") then return end
    if element.get_mod() ~= script.mod_name then return end
    local player = game.get_player(event.player_index)
    if element.name == BUTTON then
        if player.gui.screen[FRAME] then M.close(player) else M.open(player) end
    elseif element.name == "bnl_journal_close" then
        M.close(player)
    end
end

local function on_closed(event)
    local element = event.element
    if element and element.valid and element.name == FRAME and element.get_mod() == script.mod_name then element.destroy() end
end

local function on_joined(event)
    local s = storage.bnl
    if not (s and s.journal and s.journal.entries[1]) then return end
    local player = game.get_player(event.player_index)
    if player then M.refresh(player) end
end

events.on(defines.events.on_gui_click, on_click)
events.on(defines.events.on_gui_closed, on_closed)
events.on(defines.events.on_player_created, function(event)
    local s = storage.bnl
    if not (s and s.journal and (s.goals or s.journal.entries[1])) then return end
    -- Make the journal available before the shared toolbar is ordered on join.
    local player = game.get_player(event.player_index)
    if player then button(player) end
end)
events.on(defines.events.on_player_joined_game, on_joined)

commands.add_command("bnl-journal", {"bnl.journal-command"}, function(command)
    local player = command.player_index and game.get_player(command.player_index)
    if player and storage.bnl and storage.bnl.journal then M.open(player) end
end)

return M
