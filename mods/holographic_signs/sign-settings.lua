-- Only portable fields cross an editor, blueprint or clone boundary. Render
-- objects, chart tags and the entity itself belong to the live destination.
local M = {}
local fields = {"text", "textbox", "show_textbox", "add_tag", "plain_text", "state", "input", "sub_option",
    "icon", "input_signal", "input_item", "input_fluid", "input_entity", "text_color"}
local kinds = {item = "item", fluid = "fluid", virtual = "virtual_signal", recipe = "recipe", entity = "entity",
    ["space-location"] = "space_location", ["asteroid-chunk"] = "asteroid_chunk", quality = "quality"}

local function quality(value)
    if type(value) == "string" and prototypes.quality[value] then return value end
end

local function named(value, kind)
    local name = type(value) == "table" and value.name or value
    if type(name) == "string" and prototypes[kind][name] then return name end
end

local function signal(value)
    local kind = type(value) == "table" and value.type or "item"
    local name = kinds[kind] and named(value, kinds[kind])
    if not name then return end
    local result = {type = kind, name = name}
    if type(value) == "table" then result.quality = quality(value.quality) end
    return result
end

local function finite(value)
    return type(value) == "number" and value > -math.huge and value < math.huge
end

local function channel(value, scale)
    return math.max(0, math.min(1, value / scale))
end

function M.copy(source, is_valid_input)
    if type(source) ~= "table" then return end
    local data = {}
    for _, key in ipairs({"text", "textbox"}) do
        if type(source[key]) == "string" then data[key] = source[key] end
    end
    for _, key in ipairs({"show_textbox", "add_tag", "plain_text"}) do
        if type(source[key]) == "boolean" then data[key] = source[key] end
    end
    if source.state == "left" or source.state == "right" then data.state = source.state end
    if type(source.input) == "string" and is_valid_input(source.input) then data.input = source.input end
    local option = source.sub_option
    if finite(option) and option % 1 == 0 and option >= 1 and option <= 6 then data.sub_option = option end
    data.icon = signal(source.icon)
    data.input_signal = signal(source.input_signal)
    if source.input_signal and not data.input_signal and (data.input == "hs_signal" or data.input == "hs_hologram_image") then
        -- A removed explicit signal is not a request for the first circuit signal.
        data.input = nil
    end
    local item = named(source.input_item, "item")
    if item then
        if storage.item_elem_type == "item-with-quality" and data.input ~= "hs_item_launched_here" and data.input ~= "hs_item_launched" then
            data.input_item = {name = item}
            if type(source.input_item) == "table" then data.input_item.quality = quality(source.input_item.quality) end
        else
            data.input_item = item
        end
    end
    data.input_fluid = named(source.input_fluid, "fluid")
    data.input_entity = named(source.input_entity, "entity")
    local color = source.text_color
    if type(color) == "table" and finite(color.r) and finite(color.g) and finite(color.b) then
        local scale = math.max(color.r, color.g, color.b) > 1 and 255 or 1
        data.text_color = {r = channel(color.r, scale), g = channel(color.g, scale), b = channel(color.b, scale)}
        if finite(color.a) then data.text_color.a = channel(color.a, color.a > 1 and 255 or 1) end
    end
    return data
end

function M.assign(destination, settings)
    for _, field in ipairs(fields) do destination[field] = settings[field] end
end

local function revision(sign)
    return sign and (sign.editor_revision or 1) or 0
end

function M.begin(player, entity, settings)
    local live = storage.signs[entity.unit_number]
    local draft = settings or {}
    draft.entity = entity
    draft.force_index = entity.force_index
    draft.base_revision = revision(live)
    storage.players[player.name] = nil -- pre-index editor reference, never a draft
    storage.players[player.index] = draft
    return draft
end

function M.frame(player)
    local frame = player and player.gui.screen.frame_holo_sign
    if frame and frame.valid and frame.get_mod() == script.mod_name then return frame end
end

function M.close(player, expected)
    local frame = M.frame(player)
    if expected and frame ~= expected then return end
    storage.players[player.index], storage.players[player.name] = nil, nil
    if frame then frame.destroy() end
end

function M.event(event)
    local element = event.element
    if not (element and element.valid and element.get_mod() == script.mod_name) then return end
    local player = game.get_player(event.player_index)
    local frame = M.frame(player)
    if not frame then return end
    local parent = element
    while parent and parent ~= frame do parent = parent.parent end
    if not parent then return end
    local draft = storage.players[player.index]
    local entity = draft and draft.entity
    if not (entity and entity.valid and draft.base_revision and entity.name == "hs_holo_sign"
        and entity.force_index == draft.force_index and player.force_index == draft.force_index) then
        M.close(player, frame)
        player.print({"hs_edit_unavailable"})
        return
    end
    return player, draft, frame
end

-- A switch was always immediate. Commit just the switch; the unconfirmed
-- text, selector and colour must not become live as a side effect.
function M.commit(player, draft, settings)
    local entity = draft.entity
    local live = storage.signs[entity.unit_number]
    if revision(live) ~= draft.base_revision or (live and live.entity ~= entity) then
        player.print({"hs_edit_conflict"})
        return
    end
    live = live or {entity = entity}
    if settings then
        -- Circuit red/green may have changed the state while the form was open.
        settings.state = live.state or draft.state
        M.assign(live, settings)
    else
        live.state = draft.state
    end
    live.editor_revision = draft.base_revision + 1
    live.last_user = player.name
    draft.base_revision = live.editor_revision
    return live
end

function M.replaced(previous)
    return revision(previous) + 1
end

return M
