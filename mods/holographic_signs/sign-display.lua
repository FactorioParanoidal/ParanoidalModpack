local inputs = require('sign-inputs')
local charge = require('sign-charge')
local M = {}
local white = {r=1, g=1, b=1}
local layers = {'the_plain_text', 'animation', 'big_hologram_render'}

local function remove(data, key)
    local object = data[key]
    data[key] = nil
    if object and object.valid then object.destroy() end
end

local function remove_text(data)
    remove(data, 'the_plain_text')
    data.rendered_color, data.rendered_text = nil, nil
end

function M.clear(data)
    if data.entity and data.entity.valid then clear_speach_bubble(data.entity) end
    remove_text(data)
    remove(data, 'animation')
    remove(data, 'big_hologram_render')
    remove(data, 'maptag')
end

local function sprite_path(icon)
    if not (icon and icon.name) then return end
    local kind = icon.type == 'virtual' and 'virtual-signal' or icon.type or 'item'
    return kind .. '/' .. icon.name
end

-- Only the projected signal uses world art. Rich text, chart tags and images
-- supplied by a remote provider keep their original sprite paths.
local projection_path = sprite_path
if script.active_mods['Paranoidal-PixelArt'] then
    local resolve = require('__Paranoidal-PixelArt__/sprite')
    projection_path = function(icon)
        if icon and icon.name then return resolve(icon.type, icon.name) end
    end
end

local function valid_sprite(path)
    if type(path) == 'string' and helpers.is_valid_sprite_path(path) then return path end
end

local function rich_icon(icon)
    if not icon then return '' end
    if (icon.type or 'item') == 'item' and icon.quality then
        return '[item=' .. icon.name .. ',quality=' .. icon.quality .. ']'
    end
    local image = valid_sprite(sprite_path(icon))
    return image and '[img=' .. image .. ']' or ''
end

local function same_icon(a, b)
    if not a or not b then return a == b end
    return (a.type or 'item') == (b.type or 'item') and a.name == b.name
        and (a.quality or 'normal') == (b.quality or 'normal')
end

local function needs_tag(data, entity)
    if not data.add_tag or not (data.icon or (data.text and data.text ~= '')) then return false end
    local tag, pos = data.maptag, entity.position
    if tag and tag.valid then
        local old = tag.position
        return tag.surface ~= entity.surface or tag.force ~= entity.force or old.x ~= pos.x or old.y ~= pos.y
    end
    return entity.force.is_chunk_charted(entity.surface, {math.floor(pos.x/32), math.floor(pos.y/32)})
end

local function update_tag(data, entity, icon, text)
    if not data.add_tag or (not icon and text == '') then remove(data, 'maptag'); return end
    local tag, target = data.maptag, entity.position
    if tag and tag.valid and tag.force == entity.force and tag.surface == entity.surface then
        if tag.text ~= text then tag.text = text end
        if not same_icon(tag.icon, icon) then tag.icon = icon end
        local pos = tag.position
        if pos.x ~= target.x or pos.y ~= target.y then tag.position = target end
    else
        remove(data, 'maptag')
        data.maptag = entity.force.add_chart_tag(entity.surface, {icon=icon, text=text, position=target})
    end
end

local function project(data, entity, image, scale)
    if not image then remove(data, 'big_hologram_render'); return end
    local render = data.big_hologram_render
    if render and render.valid then
        if render.sprite ~= image then render.sprite = image end
        if render.x_scale ~= scale then render.x_scale = scale end
        if render.y_scale ~= scale then render.y_scale = scale end
    else
        data.big_hologram_render = rendering.draw_sprite{sprite=image, x_scale=scale, y_scale=scale,
            target={entity=entity, offset={0,-2}}, surface=entity.surface}
    end
end

local function draw_caption(data, entity, text)
    local color = data.text_color or white
    if not data.plain_text or text == '' then
        remove_text(data)
        if text == '' then clear_speach_bubble(entity); return end
        Entity_Speak(entity, '[color=' .. color.r .. ',' .. color.g .. ',' .. color.b .. ']' .. text .. '[/color]')
        return
    end
    clear_speach_bubble(entity)
    local render = data.the_plain_text
    if not (render and render.valid) then
        data.the_plain_text = rendering.draw_text{text=text, surface=entity.surface,
            target={entity=entity, offset={-1,-1}}, color=color, use_rich_text=true}
        data.rendered_color = {r=color.r, g=color.g, b=color.b, a=color.a}
    else
        local old = data.rendered_color
        if not old or old.r ~= color.r or old.g ~= color.g or old.b ~= color.b or old.a ~= color.a then
            render.color = color
            data.rendered_color = {r=color.r, g=color.g, b=color.b, a=color.a}
        end
        if data.rendered_text ~= text then render.text = text end
    end
    data.rendered_text = text
end

local function interpolate(text, value)
    if type(value) ~= 'number' and type(value) ~= 'string' then return text end
    value = tostring(value)
    if text == '' then return value end
    if not text:find('|#|', 1, true) then return text .. ' ' .. value end
    -- A remote source can legitimately return a percent sign.
    return (text:gsub('|#|', function() return value end))
end

local function apply_valid(data, entity, memo)
    if data.surface_index ~= entity.surface_index then
        M.clear(data)
        data.surface_index = entity.surface_index
    end
    if storage.all_turned_off or data.state == 'left' then M.clear(data); return end
    local text, icon, image, scale = data.text or '', data.icon
    if data.input then
        local value, dynamic_icon
        value, dynamic_icon, image, scale = inputs.read(data, entity, entity.force, memo, charge.read, projection_path)
        -- Remote inputs can invalidate the sign or supply an arbitrary image.
        if not entity.valid then M.clear(data); return end
        text, icon = interpolate(text, value), dynamic_icon or icon
        if image then image = valid_sprite(image) end
    end
    local caption = rich_icon(icon) .. text
    draw_caption(data, entity, caption)
    project(data, entity, image, scale)
    if caption == '' and not image then remove(data, 'animation')
    elseif not (data.animation and data.animation.valid) then
        data.animation = rendering.draw_sprite{sprite='hs_hologram', x_scale=0.4, y_scale=0.5,
            target={entity=entity, offset={0,-1.1}}, surface=entity.surface}
    end
    update_tag(data, entity, icon, text)
end

function M.apply(data, memo)
    local entity = data.entity
    if not (entity and entity.valid) then M.clear(data); return end
    apply_valid(data, entity, memo)
end

local red = {type='virtual', name='signal-red'}
local green = {type='virtual', name='signal-green'}
local wire = defines.wire_connector_id
local function raised(entity, signal)
    return entity.get_signal(signal, wire.circuit_red) == 1 or entity.get_signal(signal, wire.circuit_green) == 1
end

local function refresh(data, entity)
    local previous = data.state or 'right'
    -- Compare individual wires, not their sum. Red takes precedence even while hidden.
    if raised(entity, red) then data.state = 'left'
    elseif raised(entity, green) then data.state = 'right' end
    if previous ~= (data.state or 'right') then return true end
    if storage.all_turned_off or data.state == 'left' then return false end
    if data.input or data.surface_index ~= entity.surface_index or needs_tag(data, entity) then return true end
    for _, key in ipairs(layers) do
        local object = data[key]
        if object and not object.valid then return true end
    end
    if data.animation and not data.plain_text then
        local entry = storage.entity_speech[entity.unit_number]
        return not (entry and entry.bubble and entry.bubble.valid)
    end
    return false
end

function M.update(all)
    local memo = {}
    for id, data in pairs(storage.signs) do
        local entity = data.entity
        if not (entity and entity.valid) then
            M.clear(data)
            storage.signs[id] = nil
        elseif all or refresh(data, entity) then apply_valid(data, entity, memo) end
    end
end

return M
