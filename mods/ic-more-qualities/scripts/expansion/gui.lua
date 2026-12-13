-- GUI of the quality-control expansion:
--   * the quality-control panel (shortcut / Ctrl+Shift+Q): production, refinement and orders tabs;
--   * panels attached to the vanilla GUI of a workshop, a control post and any assembling machine
--     or furnace (production mode).
-- Elements carry tags.ic = action; dynamic parts are rebuilt only while they are open.
local names = require("scripts.expansion.names")
local rules = require("scripts.expansion.rules")
local model = require("scripts.defects.model")
local workshop = require("scripts.expansion.workshop")
local post = require("scripts.expansion.post")
local modes = require("scripts.expansion.modes")
local stats = require("scripts.stats")

local M = {}
local PANEL = "ic_quality_panel"
local RELATIVE = "ic_quality_relative"

---------------------------------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------------------------------
function M.player_settings(index)
    storage.ic_players = storage.ic_players or {}
    local settings = storage.ic_players[index]
    if not settings then
        settings = {alerts = true, notify = true}
        storage.ic_players[index] = settings
    end
    return settings
end

local function percent(value, digits)
    return string.format("%." .. (digits or 1) .. "f%%", (value or 0) * 100)
end

local function packs(durability)
    return string.format("%.1f", (durability or 0) / rules.PACK_DURABILITY)
end

local function quality_rich(name)
    return "[quality=" .. name .. "]"
end

local function grade_caption(grade)
    if grade == 0 then return {"", quality_rich("normal"), " ", {"ic-quality.grade-0"}} end
    return {"", quality_rich(model.quality_name(grade)), " ", {"ic-quality.grade-" .. tostring(-grade)}}
end

local function label(parent, caption, style, tooltip)
    local element = parent.add({type = "label", caption = caption, style = style, tooltip = tooltip})
    return element
end

local function heading(parent, caption)
    local element = label(parent, caption, "caption_label")
    element.style.top_margin = 6
    return element
end

local function stretch(element)
    element.style.horizontally_stretchable = true
    return element
end

local function progressbar(parent, value, caption, width)
    local bar = parent.add({type = "progressbar", value = math.max(0, math.min(1, value or 0)), caption = caption})
    bar.style.width = width or 260
    return bar
end

local function key_value_table(parent)
    local tbl = parent.add({type = "table", column_count = 2})
    tbl.style.horizontal_spacing = 16
    tbl.style.vertical_spacing = 2
    return tbl
end

local function row(tbl, key, value, tooltip)
    label(tbl, key, nil, tooltip)
    local value_label = label(tbl, value, "bold_label", tooltip)
    return value_label
end

local status_sprites = {
    working = "utility/status_working", reset = "utility/status_working", passing = "utility/status_working",
    ["no-resource"] = "utility/status_not_working", ["no-power"] = "utility/status_not_working",
}
local function status_sprite(key)
    return status_sprites[key] or "utility/status_yellow"
end

local function titlebar(frame, caption, close_action)
    local bar = frame.add({type = "flow", direction = "horizontal"})
    bar.drag_target = frame
    label(bar, caption, "frame_title").ignored_by_interaction = true
    local filler = bar.add({type = "empty-widget", style = "draggable_space_header"})
    filler.style.height = 24
    filler.style.horizontally_stretchable = true
    filler.ignored_by_interaction = true
    bar.add({type = "sprite-button", style = "close_button", sprite = "utility/close",
        tooltip = {"gui.close"}, tags = {ic = close_action}})
end

local function find_entity_by_unit(unit)
    for _, root in ipairs({storage.ic_workshops, storage.ic_posts, storage.ic_modes}) do
        local record = root and root.records[unit]
        if record and record.entity.valid then return record.entity end
    end
end

-- player.opened may also be a gui_type number or another object: only entities count.
local function opened_entity(player)
    local entity = player.opened
    local kind = type(entity)
    if (kind == "userdata" or kind == "table") and entity.object_name == "LuaEntity" and entity.valid then return entity end
end

local function sorted_qualities(include_defects)
    local list = {}
    for name, quality in pairs(prototypes.quality) do
        if not quality.hidden and (include_defects or not model.is_defect(name)) then list[#list + 1] = quality end
    end
    table.sort(list, function(a, b)
        local ga, gb = model.grade_of(a.name), model.grade_of(b.name)
        if ga ~= gb then return ga < gb end
        if a.level ~= b.level then return a.level < b.level end
        return a.order < b.order
    end)
    return list
end

---------------------------------------------------------------------------------------------------
-- Panel: production tab
---------------------------------------------------------------------------------------------------
local function distribution_rows(parent, level)
    local tbl = parent.add({type = "table", column_count = 4, style = "bordered_table"})
    for _, caption in ipairs({{"ic-quality.col-grade"}, {"ic-quality.col-now"}, {"ic-quality.col-next"},
        {"ic-quality.col-careful"}}) do
        label(tbl, caption, "bold_label")
    end
    local now = model.distribution(level)
    local next_level = math.min(10, level + 1)
    local next_d = model.distribution(next_level)
    local careful = model.distribution(rules.effective_level(level, rules.modes.careful))
    for grade = -5, 0 do
        label(tbl, grade_caption(grade))
        label(tbl, percent(now[grade], 2))
        label(tbl, percent(next_d[grade], 2))
        label(tbl, percent(careful[grade], 2))
    end
end

local function warnings_of(force)
    local result = {}
    local s = storage.ic_defects
    local prefix = force.index .. ":"
    for key in pairs(s and s.warnings or {}) do
        if key:sub(1, #prefix) == prefix then
            local status, name = key:sub(#prefix + 1):match("^([^:]+):(.+)$")
            if status and name then result[#result + 1] = {status = status, name = name} end
        end
    end
    table.sort(result, function(a, b) return a.name < b.name end)
    return result
end

-- After quality control 10 no new defects appear: texts about them are hidden.
local function defects_over(force)
    return model.completed_level(force.technologies) >= 10
end

local function lookup_result(parent, item, over)
    local suffix = over and "-clean" or ""
    if not item then
        label(parent, {"ic-quality.lookup-empty" .. suffix}).style.single_line = false
        return
    end
    local classification = prototypes.mod_data["ic-defects-classification"]
    local data = classification and classification.data or {}
    local finished, no_defect = data.finished or {}, data.no_defect or {}
    local expansion = prototypes.mod_data[names.mod_data]
    local reasons = expansion and expansion.data.reasons or {}
    local text
    if finished[item] and no_defect[item] and not over then
        text = {"ic-quality.lookup-no-defect", "[item=" .. item .. "]"}
    elseif finished[item] then
        text = {"ic-quality.lookup-finished" .. suffix, "[item=" .. item .. "]"}
    else
        local reason = reasons[item]
        text = {"ic-quality.lookup-material" .. suffix, "[item=" .. item .. "]",
            reason and {"ic-quality.reason-" .. reason} or {"ic-quality.reason-intermediate"}}
    end
    local line = label(parent, text)
    line.style.single_line = false
    line.style.maximal_width = 520
    local entry = workshop.costs()[item]
    if entry then
        local tbl = key_value_table(parent)
        row(tbl, {"ic-quality.attempt-cost"}, {"ic-quality.packs-seconds", packs(entry.cost), string.format("%.1f", entry.seconds)})
        row(tbl, {"ic-quality.science-kinds"}, entry.kinds and tostring(entry.kinds) or {"ic-quality.no-research"})
        row(tbl, {"ic-quality.max-health"}, entry.health and tostring(entry.health) or "—")
    end
end

local function production_dynamic(parent, player)
    local force = player.force
    local level = model.completed_level(force.technologies)
    local top = parent.add({type = "flow", direction = "horizontal"})
    top.style.vertical_align = "center"
    label(top, {"ic-quality.control-level", level}, "caption_label")
    progressbar(top, level / 10, nil, 200)
    local counters = stats.get(force.index)
    if level >= 10 then
        local mtbl = key_value_table(parent)
        row(mtbl, {"ic-quality.mode-careful-ops"}, tostring(counters["mode.careful"] or 0))
        row(mtbl, {"ic-quality.mode-precise-ops"}, tostring(counters["mode.precise"] or 0))
        return
    end

    heading(parent, {"ic-quality.distribution"})
    distribution_rows(parent, level)

    -- Grades the mechanics gave to new finished products (handcraft and machines).
    local grades = parent.add({type = "flow", direction = "horizontal"})
    grades.style.top_margin = 6
    label(grades, {"ic-quality.assigned"})
    for grade = -5, 0 do
        label(grades, {"", quality_rich(model.quality_name(grade)), " ", tostring(counters["grade." .. grade] or 0)})
    end
    local mtbl = key_value_table(parent)
    row(mtbl, {"ic-quality.mode-careful-ops"}, tostring(counters["mode.careful"] or 0))
    row(mtbl, {"ic-quality.mode-precise-ops"}, tostring(counters["mode.precise"] or 0))

    local skipped = warnings_of(force)
    heading(parent, {"ic-quality.skipped", #skipped})
    if #skipped == 0 then
        label(parent, {"ic-quality.skipped-none"})
    else
        local stbl = parent.add({type = "table", column_count = 2})
        for index = 1, math.min(20, #skipped) do
            local entry = skipped[index]
            local prototype = prototypes.entity[entry.name]
            label(stbl, {"", "[entity=" .. entry.name .. "] ", prototype and prototype.localised_name or entry.name})
            label(stbl, {"ic-quality.skip-reason-" .. entry.status})
        end
    end
end

local function production_tab(content, player)
    local dynamic = content.add({type = "flow", name = "dyn", direction = "vertical"})
    production_dynamic(dynamic, player)
    content.add({type = "line"}).style.top_margin = 6
    heading(content, {"ic-quality.lookup"})
    local settings = M.player_settings(player.index)
    local flow = content.add({type = "flow", direction = "horizontal"})
    local button = flow.add({type = "choose-elem-button", elem_type = "item", tags = {ic = "lookup"}})
    button.elem_value = settings.lookup
    local result = flow.add({type = "flow", name = "lookup_result", direction = "vertical"})
    lookup_result(result, settings.lookup, defects_over(player.force))
end

---------------------------------------------------------------------------------------------------
-- Panel: refinement tab
---------------------------------------------------------------------------------------------------
local function workshops_of(force)
    local list = {}
    local s = storage.ic_workshops
    for _, record in pairs(s and s.records or {}) do
        if record.entity.valid and record.entity.force == force then list[#list + 1] = record end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function forecast(parent, value)
    if not (value and value.name) then
        label(parent, {"ic-quality.forecast-empty"}).style.single_line = false
        return
    end
    if not workshop.refinable(value.name) then
        label(parent, {"ic-quality.forecast-not-refinable", "[item=" .. value.name .. "]"}).style.single_line = false
        return
    end
    local grade = model.grade_of(value.quality or "normal")
    local cost, seconds = workshop.cost_of(value.name)
    local tbl = key_value_table(parent)
    row(tbl, {"ic-quality.attempt-cost"}, {"ic-quality.packs-seconds", packs(cost), string.format("%.1f", seconds)})
    if grade >= 0 then
        row(tbl, {"ic-quality.forecast-result"}, {"ic-quality.forecast-not-defect"})
        return
    end
    local expected = rules.expected_attempts(grade)
    row(tbl, {"ic-quality.expected-attempts"}, string.format("%.2f", expected))
    row(tbl, {"ic-quality.expected-resource"}, {"ic-quality.packs", packs(expected * cost)})
    row(tbl, {"ic-quality.expected-time"}, {"ic-quality.seconds", string.format("%.0f", expected * seconds)})
    local d = rules.refine_distribution(grade)
    local flow = parent.add({type = "flow", direction = "horizontal"})
    label(flow, {"ic-quality.one-attempt"})
    for target = grade, 0 do
        if d[target] and d[target] > 0 then label(flow, {"", quality_rich(model.quality_name(target)), " ", percent(d[target], 3)}) end
    end
end

local function refinement_dynamic(parent, player)
    local list = workshops_of(player.force)
    heading(parent, {"ic-quality.workshops", #list})
    if #list == 0 then
        label(parent, {"ic-quality.workshops-none"}).style.single_line = false
    else
        local scroll = parent.add({type = "scroll-pane", style = "naked_scroll_pane"})
        scroll.style.maximal_height = 220
        local tbl = scroll.add({type = "table", column_count = 6, style = "bordered_table"})
        for _, caption in ipairs({"", {"ic-quality.col-item"}, {"ic-quality.col-state"}, {"ic-quality.col-progress"},
            {"ic-quality.col-resource"}, ""}) do
            label(tbl, caption, "bold_label")
        end
        for index = 1, math.min(60, #list) do
            local record = list[index]
            local info = workshop.describe(record)
            tbl.add({type = "sprite", sprite = status_sprite(info.status)})
            if info.item and prototypes.item[info.item] then
                label(tbl, {"", "[item=" .. info.item .. "] ", info.grade and grade_caption(info.grade) or ""})
            else
                label(tbl, "—")
            end
            label(tbl, {"ic-quality.workshop-state-" .. info.status})
            progressbar(tbl, info.kind == "refine" and info.progress or 0, nil, 110)
            label(tbl, {"ic-quality.packs", packs(info.available)})
            tbl.add({type = "sprite-button", style = "tool_button", sprite = "utility/gps_map_icon",
                tooltip = {"ic-quality.show"}, tags = {ic = "show", unit = record.id}})
        end
    end

    local counters = stats.get(player.force.index)
    heading(parent, {"ic-quality.refine-stats"})
    local attempts = counters["refine.attempts"] or 0
    local success = counters["refine.success"] or 0
    local tbl = key_value_table(parent)
    row(tbl, {"ic-quality.attempts"}, tostring(attempts))
    row(tbl, {"ic-quality.success-rate"}, attempts > 0
        and {"ic-quality.success-vs-expected", percent(success / attempts), percent(rules.SUCCESS, 0), attempts}
        or {"ic-quality.success-expected", percent(rules.SUCCESS, 0)})
    row(tbl, {"ic-quality.jumps"}, {"ic-quality.jumps-value", counters["refine.jump1"] or 0,
        counters["refine.jump2"] or 0, counters["refine.jump3"] or 0})
    local by_mode = 0
    for _, name in ipairs({"careful", "precise"}) do
        local count = counters["refine.mode." .. name] or 0
        by_mode = by_mode + count
        row(tbl, {"ic-quality.ws-mode-attempts", {"ic-quality.mode-" .. name}}, tostring(count))
    end
    row(tbl, {"ic-quality.normalized"}, tostring(counters["refine.normalized"] or 0))
    row(tbl, {"ic-quality.resets"}, tostring(counters["refine.resets"] or 0))
    row(tbl, {"ic-quality.passed"}, tostring(counters["refine.passed"] or 0))
    local resource = counters["refine.resource"] or 0
    row(tbl, {"ic-quality.resource-spent"}, {"ic-quality.packs", packs(resource)})
    local improved = success + by_mode
    row(tbl, {"ic-quality.resource-per-success"}, improved > 0 and {"ic-quality.packs", packs(resource / improved)} or "—")
end

local function refinement_tab(content, player)
    local dynamic = content.add({type = "flow", name = "dyn", direction = "vertical"})
    refinement_dynamic(dynamic, player)
    content.add({type = "line"}).style.top_margin = 6
    heading(content, {"ic-quality.forecast"})
    local settings = M.player_settings(player.index)
    local flow = content.add({type = "flow", direction = "horizontal"})
    local button = flow.add({type = "choose-elem-button", elem_type = "item-with-quality", tags = {ic = "forecast"}})
    if settings.forecast then button.elem_value = settings.forecast end
    local result = flow.add({type = "flow", name = "forecast_result", direction = "vertical"})
    forecast(result, settings.forecast)
    content.add({type = "line"}).style.top_margin = 6
    content.add({type = "checkbox", caption = {"ic-quality.alerts"}, tooltip = {"ic-quality.alerts-tooltip"},
        state = settings.alerts ~= false, tags = {ic = "alerts"}})
    content.add({type = "checkbox", caption = {"ic-quality.notify"}, state = settings.notify ~= false,
        tags = {ic = "notify"}})
end

---------------------------------------------------------------------------------------------------
-- Panel: orders tab
---------------------------------------------------------------------------------------------------
local function order_caption(order)
    if not order.item then return {"ic-quality.order-none"} end
    return {"", "[item=" .. order.item .. "] ", {"ic-quality.order-up-to"}, " ", quality_rich(order.quality)}
end

local function orders_dynamic(parent, player)
    local list = {}
    local s = storage.ic_posts
    local force
    for _, record in pairs(s and s.records or {}) do
        if record.entity.valid then
            force = force or player.force
            if record.entity.force == force then list[#list + 1] = record end
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    heading(parent, {"ic-quality.posts", #list})
    if #list == 0 then
        label(parent, {"ic-quality.posts-none"}).style.single_line = false
        return
    end
    local scroll = parent.add({type = "scroll-pane", style = "naked_scroll_pane"})
    scroll.style.maximal_height = 420
    local tbl = scroll.add({type = "table", column_count = 5, style = "bordered_table"})
    for _, caption in ipairs({{"ic-quality.col-order"}, {"ic-quality.col-state"}, {"ic-quality.col-progress"},
        {"ic-quality.col-batches"}, ""}) do
        label(tbl, caption, "bold_label")
    end
    for _, record in ipairs(list) do
        label(tbl, order_caption(record.order))
        label(tbl, {"ic-quality.order-state-" .. record.state})
        local required = record.order.required or 1
        progressbar(tbl, record.accepted / required, {"", record.accepted, " / ", required}, 140)
        label(tbl, tostring(record.batches or 0))
        tbl.add({type = "sprite-button", style = "tool_button", sprite = "utility/gps_map_icon",
            tooltip = {"ic-quality.show"}, tags = {ic = "show", unit = record.id}})
    end
end

local function orders_tab(content, player)
    local dynamic = content.add({type = "flow", name = "dyn", direction = "vertical"})
    orders_dynamic(dynamic, player)
    content.add({type = "line"}).style.top_margin = 6
    local hint = label(content, {"ic-quality.orders-hint"})
    hint.style.single_line = false
    hint.style.maximal_width = 560
end

---------------------------------------------------------------------------------------------------
-- Panel frame
---------------------------------------------------------------------------------------------------
local tabs = {
    {name = "production", caption = {"ic-quality.tab-production"}, build = production_tab, refresh = production_dynamic},
    {name = "refinement", caption = {"ic-quality.tab-refinement"}, build = refinement_tab, refresh = refinement_dynamic},
    {name = "orders", caption = {"ic-quality.tab-orders"}, build = orders_tab, refresh = orders_dynamic},
}

function M.close_panel(player)
    local frame = player.gui.screen[PANEL]
    if frame then frame.destroy() end
    player.set_shortcut_toggled(names.panel_shortcut, false)
end

function M.open_panel(player)
    M.close_panel(player)
    local settings = M.player_settings(player.index)
    local frame = player.gui.screen.add({type = "frame", name = PANEL, direction = "vertical"})
    titlebar(frame, {"ic-quality.panel-title"}, "panel-close")
    local inside = frame.add({type = "frame", style = "inside_deep_frame", direction = "vertical"})
    local pane = inside.add({type = "tabbed-pane", name = "ic_panel_tabs", tags = {ic = "panel-tab"}})
    for index, tab in ipairs(tabs) do
        local button = pane.add({type = "tab", caption = tab.caption})
        local scroll = pane.add({type = "scroll-pane", name = tab.name})
        scroll.style.maximal_height = 640
        scroll.style.minimal_width = 600
        scroll.style.padding = 10
        tab.build(scroll, player)
        pane.add_tab(button, scroll)
        if settings.tab == tab.name then pane.selected_tab_index = index end
    end
    if not pane.selected_tab_index then pane.selected_tab_index = 1 end
    frame.force_auto_center()
    player.set_shortcut_toggled(names.panel_shortcut, true)
end

function M.toggle_panel(player)
    if player.gui.screen[PANEL] then M.close_panel(player) else M.open_panel(player) end
end

function M.refresh_panel(player, frame)
    frame = frame or player.gui.screen[PANEL]
    if not frame then return end
    local body = frame.children[2]
    local pane = body and body.ic_panel_tabs
    if not pane then return end
    local tab = tabs[pane.selected_tab_index or 1]
    local content = tab and pane[tab.name]
    local dynamic = content and content.dyn
    if not dynamic then return end
    dynamic.clear()
    tab.refresh(dynamic, player)
end

---------------------------------------------------------------------------------------------------
-- Relative panels
---------------------------------------------------------------------------------------------------
-- Collapsible panels (user request 2026-10-15): the state is per player and per panel kind
-- ("mode", "workshop"), expanded by default; collapsed, the panel is a square button next to the window.
local function collapsed(player, kind)
    local settings = M.player_settings(player.index)
    return settings.collapsed ~= nil and settings.collapsed[kind] == true
end

local function set_collapsed(player, kind, value)
    local settings = M.player_settings(player.index)
    settings.collapsed = settings.collapsed or {}
    settings.collapsed[kind] = value or nil
end

local function anchor_of(entity, gui_type)
    return {gui = gui_type, position = defines.relative_gui_position.right, names = {entity.name}}
end

-- help: tooltip of a native info icon next to the title; kind: the panel can be collapsed with a
-- close button (the title is then drawn by the panel itself). wide: no width cap, the frame follows
-- its content (the mode table with live values and Russian row names did not fit into 420).
local function relative_frame(player, entity, gui_type, caption, help, kind, wide)
    local old = player.gui.relative[RELATIVE]
    if old then old.destroy() end
    local frame = player.gui.relative.add({
        type = "frame", name = RELATIVE, direction = "vertical", caption = not (help or kind) and caption or nil,
        anchor = anchor_of(entity, gui_type), tags = {unit = entity.unit_number},
    })
    if not wide then frame.style.maximal_width = 420 end
    if help or kind then
        local bar = frame.add({type = "flow", name = "ic_header", direction = "horizontal"})
        bar.style.vertical_align = "center"
        bar.style.horizontal_spacing = 6
        label(bar, caption, "frame_title")
        -- Like the game: the info icon and the collapse button on the right of the title.
        local filler = bar.add({type = "empty-widget"})
        filler.style.horizontally_stretchable = true
        if help then bar.add({type = "sprite", name = "ic_help", sprite = "info", tooltip = help}) end
        if kind then
            bar.add({type = "sprite-button", style = "close_button", sprite = "utility/close",
                tooltip = {"ic-quality.collapse"}, tags = {ic = "rel-collapse", kind = kind}})
        end
    end
    local inside = frame.add({type = "frame", name = "ic_inside", style = "inside_shallow_frame_with_padding",
        direction = "vertical"})
    return inside
end

-- The collapsed panel: a square button with the icon of the selected mode.
local function collapsed_button(player, entity, gui_type, kind, mode, tooltip)
    local old = player.gui.relative[RELATIVE]
    if old then old.destroy() end
    local button = player.gui.relative.add({
        type = "sprite-button", name = RELATIVE, style = "tool_button_blue",
        sprite = mode == "normal" and "quality/normal" or ("ic-mode-" .. mode), tooltip = tooltip,
        anchor = anchor_of(entity, gui_type), tags = {unit = entity.unit_number, ic = "rel-expand", kind = kind},
    })
    button.style.width = 40
    button.style.height = 40
    button.style.padding = 5
    return button
end

local ROMAN = {"I", "II", "III"}
local SELECTED_COLOR = {0.98, 0.66, 0.22}

local function mode_caption(index, name)
    return {"", ROMAN[index], ". ", {"ic-quality.mode-" .. name}}
end

local function mode_index(name)
    for index, mode in ipairs(rules.mode_order) do if mode == name then return index end end
    return 1
end

-- Radiobuttons I-III and a table with a column per mode; the column of the selected mode is bold,
-- its header coloured. rows: {caption, values, prefix (names cells prefix..index), tooltips}.
-- value_width: the mode columns get at least this width and right-aligned values, so that live
-- values stand under each other and the columns do not jump when the values change.
local function mode_selector(inside, current, action, tooltip_suffix, rows, tags, value_width)
    for index, name in ipairs(rules.mode_order) do
        inside.add({type = "radiobutton", caption = mode_caption(index, name),
            tooltip = {"ic-quality." .. action .. "-" .. name .. "-tooltip" .. (tooltip_suffix or "")},
            state = current == name, tags = {ic = action, mode = name}})
    end
    local tbl = inside.add({type = "table", name = "ic_mode_table", column_count = 4, style = "bordered_table",
        tags = tags})
    tbl.style.top_margin = 6
    if value_width then
        for column = 2, 4 do tbl.style.column_alignments[column] = "right" end
    end
    local function cell(index, caption, name, tooltip)
        local element = tbl.add({type = "label", name = name, caption = caption, tooltip = tooltip,
            style = rules.mode_order[index] == current and "bold_label" or nil})
        if value_width then
            element.style.minimal_width = value_width
            element.style.horizontal_align = "right"
        end
        return element
    end
    label(tbl, "")
    for index in ipairs(rules.mode_order) do
        local header = cell(index, ROMAN[index])
        if rules.mode_order[index] == current then header.style.font_color = SELECTED_COLOR end
    end
    for _, line in ipairs(rows) do
        label(tbl, line[1], nil, line[5])
        for index, value in ipairs(line[2]) do
            cell(index, value, line[3] and (line[3] .. index), line[4] and line[4][index])
        end
    end
    return tbl
end

-- Live part of the workshop panel: the script progress of a pack or ammo being refined.
local function workshop_refresh(frame, entity)
    local inside = frame.ic_inside
    local box = inside and inside.ic_ws_script
    if not box then return end
    local record = workshop.get(entity)
    local sc = record and record.sc
    local show = sc ~= nil
    if box.visible ~= show then box.visible = show end
    if not show then return end
    local value = workshop.progress(record)
    local bar = box.ic_ws_bar
    if bar.value ~= value then bar.value = value end
    local text = math.floor(value * 100) .. "%"
    local pct = box.ic_ws_pct
    if pct.caption ~= text then pct.caption = text end
end

local function workshop_panel(player, entity)
    local record = workshop.track(entity)
    if not record then return end
    local gui_type = defines.relative_gui_type.furnace_gui
    local current = workshop.mode_name(record)
    if collapsed(player, "workshop") then
        collapsed_button(player, entity, gui_type, "workshop", current,
            {"ic-quality.workshop-collapsed", mode_caption(mode_index(current), current)})
        return
    end
    -- Mode and two settings: state, cost and outcomes are left to the native furnace window.
    local inside = relative_frame(player, entity, gui_type, {"ic-quality.workshop-title"},
        {"ic-quality.ws-mode-help"}, "workshop")
    local times = {}
    for index, name in ipairs(rules.mode_order) do times[index] = "×" .. rules.workshop_mode(name).time end
    mode_selector(inside, current, "ws-mode", nil, {
        {{"ic-quality.ws-row-result"}, {{"ic-quality.ws-result-normal"}, {"ic-quality.ws-result-careful"},
            {"ic-quality.ws-result-precise"}}, nil, {{"ic-quality.ws-result-normal-tooltip"}}},
        {{"ic-quality.ws-row-time"}, times},
        {{"ic-quality.ws-row-packs"}, {"×1", "×1", "×1"}},
    })
    local checks = inside.add({type = "flow", direction = "vertical"})
    checks.style.top_margin = 6
    checks.add({type = "checkbox", caption = {"ic-quality.reset-positive"}, tooltip = {"ic-quality.reset-positive-tooltip"},
        state = record.settings.reset_positive, tags = {ic = "ws-reset"}})
    checks.add({type = "checkbox", caption = {"ic-quality.circuit-control"}, tooltip = {"ic-quality.workshop-circuit-tooltip"},
        state = record.settings.circuit, tags = {ic = "ws-circuit"}})
    -- Science packs and ammo are refined by script while the furnace stands, so the native progress
    -- bar stays at 0%: this bar is shown only for them (other items keep the native bar alone).
    local box = inside.add({type = "flow", name = "ic_ws_script", direction = "horizontal"})
    box.style.top_margin = 6
    box.style.vertical_align = "center"
    label(box, {"ic-quality.col-progress"})
    -- The percentage is a separate label: a caption inside the thin bar is drawn off-centre.
    local bar = box.add({type = "progressbar", name = "ic_ws_bar", value = 0})
    bar.style.width = 220
    local pct = box.add({type = "label", name = "ic_ws_pct", caption = "0%", style = "bold_label"})
    pct.style.minimal_width = 40
    pct.style.horizontal_align = "right"
    box.visible = false
    workshop_refresh(inside.parent, entity)
end

-- Quality-module chance of the machine in every mode, as text (standard ingredients). The quality effect of
-- the machine without the beacon of its own mode.
local function mode_quality_values(entity)
    local quality_effect = modes.native_quality_effect(entity)
    local chance = math.max(0, math.min(1, quality_effect * (prototypes.quality.normal.next_probability or 0)))
    local values = {}
    for index, name in ipairs(rules.mode_order) do
        values[index] = percent(rules.boosted_chance(chance, rules.modes[name].boost), 2)
    end
    return values
end

-- Number for a time or power caption: about three significant digits, no trailing zeros.
local function short_number(value)
    local digits = value >= 100 and 0 or value >= 10 and 1 or value >= 1 and 2 or 3
    local text = string.format("%." .. digits .. "f", value)
    if digits > 0 then text = text:gsub("0+$", ""):gsub("%.$", "") end
    return text
end

local POWER_PREFIXES = {{1e12, "si-prefix-symbol-tera"}, {1e9, "si-prefix-symbol-giga"},
    {1e6, "si-prefix-symbol-mega"}, {1e3, "si-prefix-symbol-kilo"}}

-- {key, caption}: the key compares captions without reading a localised string back.
local function seconds_caption(value)
    local text = short_number(value)
    return {"s" .. text, {"time-symbol-seconds", text}}
end

local function power_caption(watts)
    for _, prefix in ipairs(POWER_PREFIXES) do
        if watts >= prefix[1] then
            local text = short_number(watts / prefix[1])
            return {prefix[2] .. text, {"", text, " ", {prefix[2]}, {"si-unit-symbol-watt"}}}
        end
    end
    local text = short_number(watts)
    return {"w" .. text, {"", text, " ", {"si-unit-symbol-watt"}}}
end

-- Operation time and power of the machine in every mode (user request 2026-11-02), {key, caption} per mode.
-- Time: the current recipe (a furnace: also the last one) at the machine speed with its quality, modules and
-- beacons. A twin crafts mode.time times slower than its machine, so the speed in normal mode is the current
-- speed x the time factor of the current mode. Power: draw while working = max energy usage of the original
-- for the machine quality x mode time x (1 + consumption bonus, the engine keeps it at -80% or more) + electric
-- drain (twins keep the drain of the original). Engine checks test-runs/ic-power1-20261102, ic-panel1-20261102:
-- the shown time and power equal the measured ones for twins, qualities, a defect grade, speed and efficiency
-- modules. A machine without a recipe draws nothing, not even the drain.
-- Without a recipe both rows show the mode multipliers; power also when the machine uses no energy.
local function mode_live_values(entity)
    local definitions = rules.modes
    local times, powers = {}, {}
    for index, name in ipairs(rules.mode_order) do
        local multiplier = "×" .. definitions[name].time
        times[index], powers[index] = {multiplier, multiplier}, {multiplier, multiplier}
    end
    local recipe_name = modes.current_recipe(entity)
    local recipe = recipe_name and prototypes.recipe[recipe_name]
    if not recipe then return times, powers end
    local current = definitions[modes.mode_name(entity)] or definitions.normal
    local speed = entity.crafting_speed
    if speed and speed > 0 then
        local normal_speed = speed * current.time
        for index, name in ipairs(rules.mode_order) do
            times[index] = seconds_caption(recipe.energy * definitions[name].time / normal_speed)
        end
    end
    local base = prototypes.entity[modes.base_name(entity.name)]
    local usage = base and not base.void_energy_source_prototype and base.get_max_energy_usage(entity.quality) or 0
    if usage > 0 then
        local factor = 1 + (entity.consumption_bonus or 0)
        local drain = entity.electric_drain or 0
        for index, name in ipairs(rules.mode_order) do
            powers[index] = power_caption((usage * definitions[name].time * factor + drain) * 60)
        end
    end
    return times, powers
end

local function captions_of(pairs_list)
    local list = {}
    for index, pair in ipairs(pairs_list) do list[index] = pair[2] end
    return list
end

local function mode_panel(player, entity, gui_type)
    local current = modes.mode_name(entity)
    if collapsed(player, "mode") then
        collapsed_button(player, entity, gui_type, "mode", current,
            {"ic-quality.mode-collapsed", mode_caption(mode_index(current), current)})
        return
    end
    local force = entity.force
    local level = model.completed_level(force.technologies)
    local over = level >= 10
    local suffix = over and "-clean" or ""
    local inside = relative_frame(player, entity, gui_type, {"ic-quality.mode-title"}, {"ic-quality.mode-help" .. suffix}, "mode",
        true)

    -- Worst grade as a number: 0 standard, −1…−5 defects.
    local function worst(mode)
        if mode.no_defect then return "0" end
        local grade = -5 + math.floor(rules.effective_level(level, mode) / 2)
        return grade == 0 and "0" or ("−" .. -grade)
    end
    -- Chance that a new finished product gets any defect.
    local function defect(mode)
        if mode.no_defect then return percent(0, 2) end
        return percent(1 - model.distribution(rules.effective_level(level, mode))[0], 2)
    end
    local m = rules.modes
    local times, powers = mode_live_values(entity)
    local multipliers = {}
    for index, name in ipairs(rules.mode_order) do multipliers[index] = "×" .. m[name].time end
    local rows = {
        {{"ic-quality.row-time"}, captions_of(times), "time_", multipliers, {"ic-quality.row-time-tooltip"}},
        {{"ic-quality.row-power"}, captions_of(powers), "power_", multipliers, {"ic-quality.row-power-tooltip"}},
    }
    if not over then
        rows[#rows + 1] = {{"ic-quality.row-worst"}, {worst(m.normal), worst(m.careful), worst(m.precise)}}
        rows[#rows + 1] = {{"ic-quality.row-defect"}, {defect(m.normal), defect(m.careful), defect(m.precise)}}
    end
    rows[#rows + 1] = {{"ic-quality.row-quality"}, mode_quality_values(entity), "quality_"}
    -- tags.level: the live refresh rebuilds the panel when the control level changes.
    -- 64: room for a bold Russian "28.6 sec" / "9.62 MW"; longer values widen their column.
    local tbl = mode_selector(inside, current, "mode", suffix, rows, {level = level}, 64)
    for index in ipairs(rules.mode_order) do
        tbl["time_" .. index].tags = {key = times[index][1]}
        tbl["power_" .. index].tags = {key = powers[index][1]}
    end
end

-- Live part of the mode panel: the quality-module chance follows modules and beacons; a changed
-- control level rebuilds the panel. Only the opened machine is read; captions change only on a change.
local function mode_refresh(player, frame, entity)
    local inside = frame.ic_inside
    local tbl = inside and inside.ic_mode_table
    local tags = tbl and tbl.tags
    if not (tags and tags.level) then return end -- the workshop table has nothing live
    -- Modules or the recipe may change while the window is open: the mode beacon follows at once.
    modes.wake(entity)
    local level = model.completed_level(entity.force.technologies)
    if level ~= tags.level then
        M.open_entity(player, entity)
        return
    end
    for index, value in ipairs(mode_quality_values(entity)) do
        local element = tbl["quality_" .. index]
        if element and element.caption ~= value then element.caption = value end
    end
    -- Time and power follow the recipe, modules and beacons; a caption is written only when its key changed.
    local times, powers = mode_live_values(entity)
    for _, row in ipairs({{"time_", times}, {"power_", powers}}) do
        for index, pair in ipairs(row[2]) do
            local element = tbl[row[1] .. index]
            if element and element.tags.key ~= pair[1] then
                element.caption = pair[2]
                element.tags = {key = pair[1]}
            end
        end
    end
end

-- Positive quality chain from normal by `next`: list (index 1 = normal, tier 0) and tier by name.
local function quality_chain()
    local list, tiers = {}, {}
    local quality = prototypes.quality.normal
    while quality and not tiers[quality.name] do
        list[#list + 1] = quality
        tiers[quality.name] = #list - 1
        quality = quality.next
    end
    return list, tiers
end

-- A large count in words: 340, 12 thousand, 3.4 million ...; from a trillion on just "> 1 trillion" (the
-- exact number means nothing there and made the window too wide).
local function amount(value)
    if value ~= value or value >= 1e12 then return {"ic-quality.amount-huge"} end
    if value < 1000 then return tostring(math.floor(value + 0.5)) end
    for _, step in ipairs({{1e9, "b"}, {1e6, "m"}, {1e3, "k"}}) do
        if value >= step[1] then
            local short = value / step[1]
            return {"ic-quality.amount-" .. step[2], short < 10 and string.format("%.1f", short)
                or tostring(math.floor(short + 0.5))}
        end
    end
end

local function wrapped(parent, caption, style, width)
    local element = label(parent, caption, style)
    element.style.single_line = false
    element.style.maximal_width = width or 360
    return element
end

local function quality_caption(quality, tier)
    return {"", quality_rich(quality.name), " ", quality.localised_name, " (", tier, ")"}
end

-- Secondary counters of a post: the tooltip of the info icon in the window header.
local function post_stats(record)
    local counters = record.processed or {}
    return {"ic-quality.post-stats-tooltip", counters.operations or 0, counters.raised or 0,
        record.sent and record.sent.good or 0, record.batches or 0, counters.material or 0}
end

-- Expected cost of one product of the goal from standard: products, artifacts (nil without the item in the
-- game), the cost of every tier and the tier by quality name. nil without an order above standard.
local function post_costs(order)
    local chain, tiers = quality_chain()
    local target = order.item and tiers[order.quality] or 0
    if target == 0 then return nil end
    local costs = rules.process_costs(chain, target + 1)
    local products = costs[1]
    local artifacts = post.material() and (products - 1) / (rules.PROCESS_TAKE - 1) / post.operations_per_material()
    return products, artifacts, costs, tiers
end

-- Highest tier of the order item inside the post (0 = only standard copies) and the goal tier: shows how far
-- the post got on the way to the goal. Not a share of the cost: every tier costs several times the previous one.
local function post_best_tier(record)
    local chain, tiers = quality_chain()
    local target = tiers[record.order.quality] or 0
    local entity = record.entity
    local inventory = entity.valid and entity.get_inventory(defines.inventory.chest)
    local best = 0
    for _, entry in pairs(inventory and inventory.get_contents() or {}) do
        local tier = entry.name == record.order.item and tiers[entry.quality or "normal"]
        if tier and tier > best then best = tier end
    end
    best = math.min(best, target)
    return best, target, chain[best + 1]
end

local function progress_row(parent, caption, value_caption, value, tooltip)
    local head = parent.add({type = "flow", direction = "horizontal"})
    label(head, caption, nil, tooltip)
    local filler = head.add({type = "empty-widget"})
    filler.style.horizontally_stretchable = true
    label(head, value_caption, "bold_label", tooltip)
    local bar = parent.add({type = "progressbar", value = math.max(0, math.min(1, value)), tooltip = tooltip})
    bar.style.horizontally_stretchable = true
end

-- Progress of the order (rebuilt on every refresh). The state is in the status strip.
local function post_dynamic(parent, record)
    if not record.order.item then return end
    local required = record.order.required or 1
    progress_row(parent, {"ic-quality.accepted"}, {"", record.accepted, " / ", required}, record.accepted / required)
    local best, target, quality = post_best_tier(record)
    if target > 0 and quality then
        progress_row(parent, {"ic-quality.post-best"},
            {"ic-quality.post-best-value", quality_rich(quality.name), quality.localised_name, best, target},
            best / target, {"ic-quality.post-best-tooltip"})
    end
    local counters = record.processed or {}
    local line = {"ic-quality.post-work-line", record.waiting_process or 0, counters.used or 0}
    local count, charge = post.material_stock(record)
    if count then
        line = {"", line, "  ·  [item=" .. post.MATERIAL .. "] ", count}
    end
    label(parent, line, nil, count and {"ic-quality.post-material-value", count, charge} or nil)
    if (record.stray or 0) > 0 then
        wrapped(parent, {"ic-quality.post-stray", record.stray}).style.font_color = {1, 0.75, 0.3}
    end
end

-- Separate window: goal, rule and the cost table of the order of one post.
local CHANCES = "ic_post_chances"
function M.close_chances(player)
    local frame = player.gui.screen[CHANCES]
    if frame then frame.destroy() end
end

local function chances_window(player, record)
    M.close_chances(player)
    local order = record.order
    local frame = player.gui.screen.add({type = "frame", name = CHANCES, direction = "vertical",
        tags = {unit = record.id}})
    titlebar(frame, {"ic-quality.process-window-title"}, "post-chances-close")
    local inside = frame.add({type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"})
    local chain, tiers = quality_chain()
    local target = tiers[order.quality] or 0
    if order.item and target > 0 then
        wrapped(inside, {"ic-quality.process-goal", "[item=" .. order.item .. "]", quality_rich(order.quality),
            prototypes.quality[order.quality].localised_name, target, #chain - 1}, "bold_label", 480)
    end
    wrapped(inside, {"ic-quality.process-rule", rules.PROCESS_TAKE, string.format("%.2f", rules.PROCESS_TICKS / 60)},
        nil, 480)
    if post.material() then
        wrapped(inside, {"ic-quality.process-payment", "[item=" .. post.MATERIAL .. "]", post.operations_per_material()},
            nil, 480)
    end
    if target == 0 then
        wrapped(inside, {"ic-quality.process-pick-quality"}, nil, 480).style.font_color = {1, 0.75, 0.3}
    else
        local costs = rules.process_costs(chain, target + 1)
        local scroll = inside.add({type = "scroll-pane", style = "naked_scroll_pane"})
        scroll.style.top_margin = 8
        scroll.style.maximal_height = 520
        local material = post.material()
        local per = post.operations_per_material()
        local tbl = scroll.add({type = "table", column_count = material and 4 or 3, style = "bordered_table"})
        label(tbl, {"ic-quality.process-col-from"}, "bold_label")
        label(tbl, {"ic-quality.process-col-chance"}, "bold_label", {"ic-quality.process-col-chance-tooltip"})
        label(tbl, {"ic-quality.process-col-cost", quality_rich(order.quality)}, "bold_label",
            {"ic-quality.process-col-cost-tooltip"})
        if material then
            label(tbl, {"ic-quality.process-col-material", "[item=" .. material .. "]"}, "bold_label",
                {"ic-quality.process-col-material-tooltip", per})
        end
        for index = 1, target do
            local quality = chain[index]
            label(tbl, quality_caption(quality, index - 1))
            label(tbl, percent(rules.process_chance(quality), 0))
            label(tbl, amount(costs[index]))
            -- Every operation turns 5 into 1: (products - 1) / 4 operations per accepted product.
            if material then
                local operations = (costs[index] - 1) / (rules.PROCESS_TAKE - 1)
                label(tbl, amount(math.max(operations / per, 0)))
            end
        end
    end
    frame.force_auto_center()
end

-- Rebuilds an open chances window of this post (the order changed).
local function refresh_chances(player, record)
    local frame = player.gui.screen[CHANCES]
    if frame and frame.tags.unit == record.id then chances_window(player, record) end
end

-- Status strip like the game windows: an LED and a short state; the details in the tooltip.
local function post_status(parent, record)
    local state, sprite, caption, tooltip = record.state, "utility/status_working", nil, nil
    local material = "[item=" .. post.MATERIAL .. "]"
    if not record.order.item then
        sprite, caption = "utility/status_not_working", {"ic-quality.post-status-empty"}
    elseif state == "idle" then
        sprite, caption = "utility/status_not_working", {"ic-quality.post-status-stopped"}
    elseif state == "done" then
        caption = {"ic-quality.post-status-done"}
    elseif state == "paused" then
        sprite, caption = "utility/status_yellow", {"ic-quality.post-status-paused"}
    elseif record.no_material then
        sprite, caption, tooltip = "utility/status_not_working", {"ic-quality.post-status-no-material", material},
            {"ic-quality.post-no-material", material}
    elseif record.no_room and prototypes.quality[record.no_room] then
        local quality = prototypes.quality[record.no_room]
        sprite, caption, tooltip = "utility/status_not_working", {"ic-quality.post-status-no-room", quality_rich(quality.name)},
            {"ic-quality.post-no-room", quality_rich(quality.name), quality.localised_name}
    elseif record.blocked then
        sprite = "utility/status_yellow"
        caption = {record.no_target and "ic-quality.post-status-missing" or "ic-quality.post-status-blocked"}
        tooltip = {record.no_target and "ic-quality.post-output-missing" or "ic-quality.post-output-blocked"}
    elseif record.paused_by_circuit then
        sprite, caption = "utility/status_yellow", {"ic-quality.post-status-circuit"}
    else
        caption = {"ic-quality.post-status-working"}
    end
    parent.add({type = "sprite", sprite = sprite, tooltip = tooltip})
    label(parent, caption, "bold_label", tooltip)
end

-- Three buttons: start (green; also resume or a new batch), pause (blue, pressed while paused), stop (red).
-- Updated on every refresh, so circuit commands are shown too.
local function post_controls_state(controls, state)
    local start, pause, stop = controls.ic_start, controls.ic_pause, controls.ic_stop
    if start then
        start.enabled = state ~= "active"
        start.tooltip = state == "paused" and {"ic-quality.order-resume"}
            or state == "done" and {"ic-quality.post-start-again"} or {"ic-quality.order-start"}
    end
    if pause then
        pause.enabled = state == "active" or state == "paused"
        pause.toggled = state == "paused"
    end
    if stop then stop.enabled = state ~= "idle" end
end

-- A small count: one decimal below 10 (artifacts per product are often fractions).
local function small_amount(value)
    if value < 10 then return string.format("%.1f", value) end
    return amount(value)
end

-- Window of the post: title with the info icon; a status strip with the controls; the order as a recipe
-- (standard item -> the item at the goal quality x quantity) with its cost; progress; rare settings.
local function post_panel(player, entity)
    local record = post.track(entity)
    if not record then return end
    post.ensure_arrow(record)
    local inside = relative_frame(player, entity, defines.relative_gui_type.container_gui, {"ic-quality.post-title"},
        post_stats(record))
    inside.style.padding = 0
    local order = record.order

    local strip = inside.add({type = "frame", name = "ic_strip", style = "subheader_frame", direction = "horizontal"})
    strip.style.horizontally_stretchable = true
    local row = strip.add({type = "flow", name = "ic_row", direction = "horizontal"})
    row.style.vertical_align = "center"
    row.style.horizontally_stretchable = true
    local status = row.add({type = "flow", name = "ic_status", direction = "horizontal"})
    status.style.vertical_align = "center"
    post_status(status, record)
    local strip_filler = row.add({type = "empty-widget"})
    strip_filler.style.horizontally_stretchable = true
    local controls = row.add({type = "flow", name = "ic_controls", direction = "horizontal"})
    controls.add({type = "sprite-button", name = "ic_start", style = "tool_button_green", sprite = "utility/play",
        tags = {ic = "post-start"}})
    controls.add({type = "sprite-button", name = "ic_pause", style = "tool_button_blue", sprite = "utility/pause",
        tooltip = {"ic-quality.order-pause"}, tags = {ic = "post-pause"}})
    controls.add({type = "sprite-button", name = "ic_stop", style = "tool_button_red", sprite = "utility/stop",
        tooltip = {"ic-quality.post-stop-tooltip"}, tags = {ic = "post-cancel"}})
    post_controls_state(controls, record.state)

    local body = inside.add({type = "flow", name = "ic_body", direction = "vertical"})
    body.style.padding = 12
    body.style.vertical_spacing = 8

    -- The order as a recipe: [standard item] 5 in 1 -> [item at the goal quality] x [quantity] [ok].
    local recipe = body.add({type = "flow", direction = "horizontal"})
    recipe.style.vertical_align = "center"
    recipe.style.horizontal_spacing = 8
    local chooser = recipe.add({type = "choose-elem-button", elem_type = "item", tooltip = {"ic-quality.post-item-tooltip"},
        tags = {ic = "post-item"}})
    chooser.elem_value = order.item
    label(recipe, {"ic-quality.post-recipe-rule", rules.PROCESS_TAKE})
    local result = recipe.add({type = "choose-elem-button", elem_type = "item-with-quality", locked = true,
        tooltip = {"ic-quality.post-result-tooltip"}, tags = {ic = "post-result"}})
    if order.item then result.elem_value = {name = order.item, quality = order.quality} end
    label(recipe, "×")
    local field = recipe.add({type = "textfield", name = "ic_post_required", text = tostring(order.required),
        numeric = true, allow_decimal = false, allow_negative = false, tooltip = {"ic-quality.order-required-tooltip"},
        tags = {ic = "post-required"}})
    field.style.width = 60
    recipe.add({type = "sprite-button", style = "item_and_count_select_confirm", sprite = "utility/check_mark",
        tooltip = {"ic-quality.order-required-confirm"}, tags = {ic = "post-required-ok"}})

    local quality_flow = body.add({type = "flow", direction = "horizontal"})
    quality_flow.style.vertical_align = "center"
    label(quality_flow, {"ic-quality.order-quality"})
    local chain = quality_chain()
    local items, selected = {}, 0
    for index = 2, #chain do
        items[index - 1] = quality_caption(chain[index], index - 1)
        if chain[index].name == order.quality then selected = index - 1 end
    end
    quality_flow.add({type = "drop-down", items = items, selected_index = selected,
        tooltip = {"ic-quality.order-quality-tooltip"}, tags = {ic = "post-quality"}}).style.width = 210
    -- In the quality row: a long cost line can no longer push it out of the window.
    quality_flow.add({type = "button", caption = {"ic-quality.process-window-open-short"},
        tooltip = {"ic-quality.process-window-open"}, tags = {ic = "post-chances"}}).style.minimal_width = 70

    -- Cost of one product before the start; the empty state explains what to do.
    if not order.item then
        wrapped(body, {"ic-quality.post-empty-hint", rules.PROCESS_TAKE}, nil, 380)
    elseif not post.is_processable(order.item) then
        wrapped(body, {"ic-quality.process-not-processable"}, nil, 380).style.font_color = {1, 0.75, 0.3}
    else
        local products, artifacts = post_costs(order)
        local cost = body.add({type = "flow", direction = "horizontal"})
        cost.style.vertical_align = "center"
        if products then
            local item = "[item=" .. order.item .. "]"
            local caption = artifacts
                and {"ic-quality.post-cost-material", amount(products), item, small_amount(artifacts),
                    "[item=" .. post.MATERIAL .. "]"}
                or {"ic-quality.post-cost", amount(products), item}
            label(cost, caption, "bold_label", {"ic-quality.post-cost-tooltip"})
        else
            label(cost, {"ic-quality.process-pick-quality"}).style.font_color = {1, 0.75, 0.3}
        end
    end

    body.add({type = "line"})
    local dynamic = body.add({type = "flow", name = "dyn", direction = "vertical"})
    dynamic.style.vertical_spacing = 4
    post_dynamic(dynamic, record)

    -- Rare settings at the bottom, one column. The output side is turned by the rotate key on the building.
    body.add({type = "line"})
    body.add({type = "checkbox", caption = {"ic-quality.circuit-control"}, tooltip = {"ic-quality.post-circuit-tooltip"},
        state = record.circuit, tags = {ic = "post-circuit"}})
    body.add({type = "checkbox", caption = {"ic-quality.order-repeat"}, state = order.repeating,
        tags = {ic = "post-repeat"}})
end

function M.open_entity(player, entity)
    M.close_entity(player)
    if not (entity and entity.valid) then return end
    if entity.name == names.workshop then
        workshop_panel(player, entity)
    elseif entity.name == names.post then
        post_panel(player, entity)
    elseif modes.eligible(entity) then
        mode_panel(player, entity, entity.type == "furnace" and defines.relative_gui_type.furnace_gui
            or defines.relative_gui_type.assembling_machine_gui)
    end
end

function M.close_entity(player)
    local frame = player.gui.relative[RELATIVE]
    if frame then frame.destroy() end
end

function M.refresh_entity(player, frame)
    frame = frame or player.gui.relative[RELATIVE]
    if not frame then return end
    local entity = opened_entity(player)
    if not entity or frame.tags.unit ~= entity.unit_number then return end
    if entity.name == names.workshop then
        workshop_refresh(frame, entity)
        return
    end
    local inside = frame.ic_inside
    if inside and inside.ic_mode_table then
        mode_refresh(player, frame, entity)
        return
    end
    local body = inside and (inside.ic_body or inside)
    local dynamic = body and body.dyn
    if not dynamic then return end
    if entity.name == names.post then
        local record = post.get(entity)
        if record then
            dynamic.clear()
            post_dynamic(dynamic, record)
            local row = inside.ic_strip and inside.ic_strip.ic_row
            if row then
                post_controls_state(row.ic_controls, record.state)
                row.ic_status.clear()
                post_status(row.ic_status, record)
            end
            local help = frame.ic_header and frame.ic_header.ic_help
            if help then help.tooltip = post_stats(record) end
        end
    end
end

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------


local function reopen(player)
    local entity = opened_entity(player)
    if entity then M.open_entity(player, entity) end
end

function M.on_click(event, hooks)
    local element = event.element
    local tags = element and element.valid and element.tags
    local action = tags and tags.ic
    if not action then return end
    local player = game.get_player(event.player_index)
    if not player then return end
    if action == "panel-close" then
        M.close_panel(player)
    elseif action == "rel-collapse" or action == "rel-expand" then
        set_collapsed(player, tags.kind, action == "rel-collapse")
        reopen(player)
    elseif action == "show" then
        local entity = find_entity_by_unit(tags.unit)
        if entity then player.centered_on = entity end
    elseif action == "post-chances-close" then
        M.close_chances(player)
    elseif action:find("^post%-") then
        local entity = opened_entity(player)
        local record = entity and post.get(entity)
        if not record then return end
        if action == "post-start" and record.state == "paused" then action = "post-pause" end
        if action == "post-chances" then
            chances_window(player, record)
            return
        elseif action == "post-start" then
            if not post.start(record) then
                local order = record.order
                player.print(not order.item and {"ic-quality.order-need-item"}
                    or (order.rank or 0) <= 0 and {"ic-quality.order-need-quality"}
                    or {"ic-quality.process-not-processable"})
            end
        elseif action == "post-pause" then
            post.pause(record)
        elseif action == "post-cancel" then
            post.cancel(record)
        elseif action == "post-rotate" then
            post.rotate(record, tags.step or 1)
        elseif action == "post-required-ok" then
            local field = element.parent and element.parent.ic_post_required
            local value = field and tonumber(field.text)
            if value and value >= 1 then post.set_order(record, {required = value}) end
        else
            return
        end
        reopen(player)
    end
end

function M.on_checked(event, hooks)
    local element = event.element
    local tags = element and element.valid and element.tags
    local action = tags and tags.ic
    if not action then return end
    local player = game.get_player(event.player_index)
    if not player then return end
    local entity = opened_entity(player)
    if action == "alerts" then
        M.player_settings(player.index).alerts = element.state
    elseif action == "notify" then
        M.player_settings(player.index).notify = element.state
    elseif action == "ws-reset" or action == "ws-circuit" then
        local record = entity and workshop.get(entity)
        if not record then return end
        if action == "ws-reset" then record.settings.reset_positive = element.state
        else workshop.set_circuit(record, element.state) end
    elseif action == "mode" then
        if entity and element.state then
            -- The machine is replaced by its mode twin; the window follows the replacement.
            local result, reason = modes.set(entity, tags.mode, hooks and hooks.track_machine)
            if not result and (reason == "marked" or reason == "protected") then
                player.create_local_flying_text({text = {"ic-quality.mode-" .. reason}, create_at_cursor = true})
            end
            reopen(player)
        end
    elseif action == "ws-mode" then
        local record = entity and workshop.get(entity)
        if record and element.state then
            workshop.set_mode(record, tags.mode)
            reopen(player)
        end
    elseif action == "post-repeat" or action == "post-circuit" then
        local record = entity and post.get(entity)
        if not record then return end
        if action == "post-repeat" then post.set_order(record, {repeating = element.state})
        else post.set_circuit(record, element.state) end
        M.refresh_entity(player)
    end
end

function M.on_elem_changed(event)
    local element = event.element
    local tags = element and element.valid and element.tags
    local action = tags and tags.ic
    if not action then return end
    local player = game.get_player(event.player_index)
    if not player then return end
    local settings = M.player_settings(player.index)
    if action == "lookup" then
        settings.lookup = element.elem_value
        local result = element.parent.lookup_result
        result.clear()
        lookup_result(result, settings.lookup, defects_over(player.force))
    elseif action == "forecast" then
        settings.forecast = element.elem_value
        local result = element.parent.forecast_result
        result.clear()
        forecast(result, settings.forecast)
    elseif action == "post-item" then
        local entity = opened_entity(player)
        local record = entity and post.get(entity)
        if record then
            post.set_order(record, {item = element.elem_value or false})
            if not element.elem_value then record.order.item = nil end
            -- The window warns about items it cannot take: rebuild it.
            reopen(player)
            refresh_chances(player, record)
        end
    end
end

function M.on_selection(event)
    local element = event.element
    local tags = element and element.valid and element.tags
    local action = tags and tags.ic
    if not action then return end
    local player = game.get_player(event.player_index)
    local entity = player and opened_entity(player)
    local record = entity and post.get(entity)
    if not record then return end
    if action == "post-quality" then
        -- The list holds the qualities above standard in chain order: index i is tier i.
        local quality = quality_chain()[element.selected_index + 1]
        if quality then post.set_order(record, {quality = quality.name}) end
        -- The result slot and the cost depend on the quality: rebuild the window.
        reopen(player)
        refresh_chances(player, record)
    end
end

function M.on_text(event)
    local element = event.element
    local tags = element and element.valid and element.tags
    if not (tags and tags.ic == "post-required") then return end
    -- Applied by Enter (on_gui_confirmed) or the confirm button: every change restarts the count.
    if event.name ~= nil and event.name == defines.events.on_gui_text_changed then return end
    local player = game.get_player(event.player_index)
    local entity = player and opened_entity(player)
    local record = entity and post.get(entity)
    local value = tonumber(element.text)
    if record and value and value >= 1 then
        post.set_order(record, {required = value})
        reopen(player)
    end
end

function M.on_tab(event)
    local element = event.element
    local tags = element and element.valid and element.tags
    if not tags or tags.ic ~= "panel-tab" then return end
    local tab = tabs[element.selected_tab_index or 1]
    if tab then
        M.player_settings(event.player_index).tab = tab.name
        local player = game.get_player(event.player_index)
        if player then M.refresh_panel(player) end
    end
end

-- Called every 10 ticks: refresh only what players have open.
function M.on_refresh(tick)
    local panel_tick = tick % 60 == 0
    for _, player in pairs(game.connected_players) do
        local gui = player.gui
        local relative = gui.relative[RELATIVE]
        if relative then M.refresh_entity(player, relative) end
        local panel = panel_tick and gui.screen[PANEL]
        if panel then M.refresh_panel(player, panel) end
    end
end

return M
