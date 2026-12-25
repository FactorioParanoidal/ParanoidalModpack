local M = {}
local directions = {'north','north_east','east','south_east','south','south_west','west','north_west'}
local function insignia(rank)
    if rank > 8 then return rank - 8, {r=1,g=0.5,b=0.15,a=1} end
    if rank > 4 then return rank - 4, {r=1,g=0.15,b=0.15,a=1} end
    return rank, {r=1,g=1,b=1,a=1}
end

function M.icons(item, rank)
    local number, tint = insignia(rank)
    local icons = item.icons and table.deepcopy(item.icons) or {{icon=item.icon, icon_size=item.icon_size}}
    -- An opaque base must stay below all masks, including the original tier marker.
    icons[#icons+1] = {icon='__HeroTurretRedux__/graphics/icons/hero-' .. number .. '-icon.png',
        icon_size=64, tint=tint}
    return icons
end

local function corner(entity)
    local box = entity.drawing_box or entity.selection_box or entity.collision_box
    local p = box and (box[1] or box.left_top)
    if p then return math.abs(p[1] or p.x) * 16, math.abs(p[2] or p.y) * 16 end
end

function M.supported(entity)
    if entity.type ~= 'artillery-turret' then return corner(entity) ~= nil end
    local picture = entity.base_picture
    return picture and (picture.layers or picture.north or picture.filename or picture.filenames or picture.stripes)
end

local function size(layer)
    if type(layer.size) == 'table' then return layer.size[1], layer.size[2] end
    return layer.size or layer.width, layer.size or layer.height
end

function M.apply(entity, rank)
    local number, tint = insignia(rank)
    local left, top = corner(entity)
    local function badge(layer, artillery)
        local w,h = size(layer)
        local x,y = left or (w or 0) / 2, top or (h or 0) / 2
        local shift = util.by_pixel(-x, y + 16)
        if artillery and h then
            local origin = layer.shift or {}
            shift = {shift[1] or shift.x, (origin[2] or origin.y or 0) + h * (layer.scale or 1) / 64 + 5/32}
        end
        local frames = layer.frame_sequence and #layer.frame_sequence or layer.frame_count or 1
        local sprite = {
            filename='__HeroTurretRedux__/graphics/entity/turret/hr-hero-' .. number .. '-base.png',
            priority='high', line_length=1, width=46, height=48, frame_count=1,
            repeat_count=layer.repeat_count or 1, shift=shift, tint=table.deepcopy(tint), scale=0.5,
        }
        -- repeat_count is uint8. A single physical frame can be referenced many times.
        if sprite.repeat_count * frames <= 255 then
            sprite.repeat_count = sprite.repeat_count * frames
        else
            sprite.frame_sequence = {}
            for i = 1, frames do sprite.frame_sequence[i] = 1 end
        end
        return sprite
    end

    local seen = {}
    local function decorate(animation, artillery)
        if not animation then return nil end
        if seen[animation] then return seen[animation] end
        if animation.north then
            for _,dir in ipairs(directions) do
                if animation[dir] then animation[dir] = decorate(animation[dir], false) end
            end
            seen[animation] = animation
            return animation
        end
        local result = animation.layers and animation or {layers={animation}}
        local layers = result.layers
        if not seen[layers] then
            local first = layers[1]
            while first and first.layers do first = first.layers[1] end
            if first then layers[#layers+1] = badge(first, artillery) end
            seen[layers] = layers
        end
        seen[animation] = result
        return result
    end

    if entity.type == 'artillery-turret' then
        entity.base_picture = decorate(entity.base_picture, true)
        return
    end
    -- In 2.1 ordinary turrets use graphics_set, even if an old base_picture survives.
    entity.graphics_set = entity.graphics_set or {}
    local base = entity.graphics_set.base_visualisation
    if not base then
        entity.graphics_set.base_visualisation = {animation=badge({}, false)}
    elseif base.animation then
        base.animation = decorate(base.animation, false)
    else
        for _,entry in ipairs(base) do entry.animation = decorate(entry.animation, false) end
    end
end
return M
