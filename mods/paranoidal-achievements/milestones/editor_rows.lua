-- Only the current page lives in the GUI. Unavailable names, exact normal quality and
-- opaque localisation trees belong to the draft, not to the choose-elem buttons.
local M = {}
local kinds = {
    item = {icon="item", elem="item-with-quality", quality=true},
    fluid = {icon="fluid", elem="fluid"},
    kill = {icon="kill", elem="entity-with-quality", quality=true},
    technology = {icon="technology", elem="technology"},
}
kinds.item_consumption = kinds.item
kinds.fluid_consumption = kinds.fluid

local function quality_name(name)
    local prototype = prototypes.quality[name]
    return prototype and prototype.localised_name or name
end

local function caption(row, prototype)
    if not row.name then return "" end
    if not prototype or row.quality and not prototypes.quality[row.quality] then
        return {"", "[color=red]", {"milestones.invalid_entry"}, " ", row.name,
            row.quality and " " .. row.quality or "", "[/color]"}
    end
    local text = prototype.localised_name
    if row.quality then text = {"", text, " (", quality_name(row.quality), ")"} end
    if row.type == "item_consumption" or row.type == "fluid_consumption" then
        text = {"", text, " (", {"milestones.type_consumption"}, ")"}
    end
    return text
end

local function repeatable(prototype)
    return prototype and prototype.max_level > prototype.level or false
end

local function infinity(flow)
    local button = flow.milestones_infinity
    if button then return button end
    -- An already open editor from the unpaged layout used an anonymous button.
    for _, child in ipairs(flow.children) do
        if child.tags.action == "milestones_settings_infinity_button" then return child end
    end
end

local function set_next(button, enabled)
    if not button then return end
    local flow = button.parent
    button.style = enabled and "milestones_selected_grey_button" or "milestones_grey_button"
    flow.milestones_settings_next_spacer.visible = not enabled
    local field = flow.milestones_settings_next_textfield
    field.visible = enabled
    if enabled and field.text == "" then field.text = "x10" end
end

function M.toggle(button)
    set_next(button, not button.parent.milestones_settings_next_textfield.visible)
end

local function add_target(flow, row)
    local kind = kinds[row.type]
    local prototype = row.name and get_milestone_prototype(row)
    local quality = row.quality or row.picker_quality or "normal"
    if not prototypes.quality[quality] then quality = "normal" end
    flow.add{type="sprite", sprite="milestones_icon_" .. kind.icon, tooltip={"milestones.type_" .. kind.icon}}
    local spec = {type="choose-elem-button", name="milestones_settings_item", elem_type=kind.elem,
        tags={action="milestones_change_setting", milestone_type=row.type}}
    -- PrototypeWithQuality.name is mandatory. An empty button has no default value at all.
    if prototype then spec[kind.elem] = kind.quality and {name=row.name, quality=quality} or row.name end
    if row.type == "kill" then spec.elem_filters = {{filter="entity-with-health"}} end
    flow.add(spec)
    if kind.quality then
        flow.add{type="checkbox", name="milestones_settings_any_quality", state=row.quality == nil,
            caption={"milestones.any_quality"}, tooltip={"milestones.any_quality_tooltip"}, tags={action="milestones_quality_mode"}}
    end
    flow.add{type="label", name="milestones_settings_label", caption=caption(row, prototype)}
    flow.add{type="empty-widget", style="flib_horizontal_pusher"}
    local editable = row.type ~= "technology" or repeatable(prototype) or row.next ~= nil or tonumber(row.quantity) ~= 1
    flow.add{type="textfield", name="milestones_settings_quantity", text=tostring(row.quantity or ""),
        numeric=true, allow_decimal=row.type ~= "technology", clear_and_focus_on_right_click=true,
        tags={action="milestones_change_setting_quantity"}, style="short_number_textfield", visible=editable,
        tooltip={"milestones.settings_quantity_tooltip"}}
    flow.add{type="sprite-button", name="milestones_infinity", sprite="milestones_infinity_icon",
        tags={action="milestones_settings_infinity_button"}, visible=editable,
        style=row.next and "milestones_selected_grey_button" or "milestones_grey_button",
        tooltip={"milestones.settings_infinity_button_tooltip"}}
    flow.add{type="textfield", name="milestones_settings_next_textfield", text=row.next or row.inactive_next or "",
        style="milestones_very_short_textfield", visible=row.next ~= nil, clear_and_focus_on_right_click=true,
        tooltip={"milestones.settings_next_textfield_tooltip"}}
    flow.add{type="empty-widget", name="milestones_settings_next_spacer", style="milestones_very_short_spacer", visible=row.next == nil}
    flow.tags = {missing_name=row.name ~= nil and not prototype, original_name=row.name,
        original_quality=row.quality, missing_quality=row.quality ~= nil and not prototypes.quality[row.quality]}
end

function M.arrows(flow, index, count)
    local arrows = flow.milestones_arrows_flow
    arrows.clear()
    local function arrow(allowed, direction, sprite)
        if not allowed then arrows.add{type="empty-widget", style="milestones_empty_button"}; return end
        arrows.add{type="sprite-button", name=sprite, sprite=sprite, style="milestones_small_button",
            tooltip={"milestones.settings_arrow_tooltip"}, tags={action="milestones_swap_setting", direction=direction}}
    end
    arrow(index > 1, -1, "milestones_arrow_up")
    arrow(index < count, 1, "milestones_arrow_down")
end

function M.add(parent, row, index, count, selected)
    local flow = parent.add{type="flow", direction="horizontal", style="milestones_horizontal_flow_big_settings"}
    if row.type == "group" then
        flow.add{type="sprite", sprite="milestones_icon_group", tooltip={"milestones.type_group"}}
        flow.add{type="label", caption={"", {"milestones.type_group"}, ":"}}
        flow.add{type="textfield", name="milestones_settings_group_name", text=row.name, clear_and_focus_on_right_click=true}
        flow.add{type="empty-widget", style="flib_horizontal_pusher"}
    elseif row.type == "alias" then
        local name = row.quality and {"milestones.settings_alias_quality", row.name, quality_name(row.quality)} or row.name
        flow.add{type="label", name="milestones_settings_alias_label",
            caption={"", {"milestones.settings_alias"}, ": ", name, " = ", row.quantity, "x ", row.equals}}
        flow.add{type="empty-widget", style="flib_horizontal_pusher"}
    else
        add_target(flow, row)
    end
    flow.add{type="flow", name="milestones_arrows_flow", direction="vertical"}
    M.arrows(flow, index, count)
    flow.add{type="checkbox", name="milestones_settings_checkbox", state=selected or false,
        tooltip={"milestones.settings_checkbox_tooltip"}, tags={action="milestones_select_setting"}}
    return flow
end

local function selection(flow, row)
    local selector, tags = flow.milestones_settings_item, flow.tags
    local value = selector.elem_value
    row.type = selector.tags.milestone_type
    row.quality, row.picker_quality = nil, nil
    if kinds[row.type].quality then
        row.name = value and value.name
        row.picker_quality = value and value.quality
        if not flow.milestones_settings_any_quality.state then
            row.quality = row.picker_quality or "normal"
            if not tags.selection_changed and not tags.quality_changed and (tags.missing_quality or tags.missing_name) then
                row.quality = tags.original_quality or "normal"
            end
        end
    else
        row.name = value
    end
    if not row.name and tags.missing_name and not tags.selection_changed then row.name = tags.original_name end
end

function M.capture(flow, row)
    -- Upgrade an old live editor lazily without discarding a multiplayer draft on load.
    if not row then
        local tags = flow.tags
        row = {source_index=tags.source_index, hidden=tags.hidden, tooltip=tags.tooltip}
        if flow.milestones_settings_alias_label then
            row = flow.milestones_settings_alias_label.tags
            row.type = "alias"
        end
    end
    if flow.milestones_settings_group_name then
        row.type, row.name = "group", flow.milestones_settings_group_name.text
    elseif flow.milestones_settings_item then
        selection(flow, row)
        local text = flow.milestones_settings_quantity.text
        if tostring(row.quantity) ~= text then row.quantity = text end
        local field = flow.milestones_settings_next_textfield
        row.next = field.visible and field.text or nil
        row.inactive_next = not field.visible and field.text or nil
    end
    return row
end

function M.changed(flow, quality_only)
    local tags = flow.tags
    if quality_only then
        tags.quality_changed = true
    else
        tags.selection_changed = true
        local value = flow.milestones_settings_item.elem_value
        if type(value) == "table" and value.quality ~= "normal" then flow.milestones_settings_any_quality.state = false end
    end
    flow.tags = tags
    local row = {}
    selection(flow, row)
    local prototype = row.name and get_milestone_prototype(row)
    if row.type == "technology" then
        local visible = repeatable(prototype)
        local button = infinity(flow)
        flow.milestones_settings_quantity.visible = visible
        if button then button.visible = visible end
        if not visible then
            flow.milestones_settings_quantity.text = "1"
            set_next(button, false)
        end
    end
    flow.milestones_settings_label.caption = caption(row, prototype)
end

return M
