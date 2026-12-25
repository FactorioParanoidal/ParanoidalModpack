-- Only the neutral surface changes. Motion is still the shared Angel C1 sheet.
local function use_body(layer, stem, crop)
    if mods["zzzparanoidal"] then
        -- Keep a single descriptor until IC has copied all modes and previews.
        layer.filename = stem .. ".png"
    elseif layer.layers then
        -- Fish and puffer are split by the standalone refugium adapter.
        layer.layers[1].filename = stem .. "-gfx-static.png"
    else
        local base, motion = table.deepcopy(layer), table.deepcopy(layer)
        local x, y, w, h = table.unpack(crop)
        base.filename = stem .. "-gfx-static.png"
        base.frame_count, base.line_length, base.repeat_count = 1, 1, layer.frame_count
        motion.filename = layer.filename:sub(1, -5) .. "-gfx-animation.png"
        motion.width, motion.height = w, h
        motion.shift = {layer.shift[1] + (x + (w - layer.width)/2)/32, layer.shift[2] + (y + (h - layer.height)/2)/32}
        return {layers = {base, motion}}
    end
    return layer
end

return function(entity, kind)
    local g = table.deepcopy(entity.graphics_set)
    entity.graphics_set = g
    local stem = "__reskins-compatibility__/graphics/entity/extendedangels/" .. kind .. "/bio-" .. kind
    if kind == "butchery" then
        g.animation.layers[1] = use_body(g.animation.layers[1], stem, {39, 81, 88, 30})
    else
        local off = g.animation.layers and g.animation.layers[2] or g.animation
        off.filename = stem .. "-off.png"
        local v = g.working_visualisations[1]
        v.animation = use_body(v.animation, stem, {41, 55, 209, 185}) -- unsplit biter only
    end
end
