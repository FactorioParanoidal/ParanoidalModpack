-- World sprites, not the "icon"/"gui-icon" presets: both presets implicitly
-- turn linear-magnification back on. Sample only the base square of any strip;
-- let the engine build filtered mipmaps for zooming out.
local flags = {"no-crop", "no-scale", "not-compressed", "mipmap", "linear-minification", "linear-mip-level"}
local by_art, additions = {}, {}
local M = {}

-- A world slot is 32 px. Unlike GUI icons, draw_sprite does not fit the
-- stack to its slot. Only constrain enlarged faces, not transparent canvases
-- of labels and floating badges. Biomass also fills its shifted void-recipe layer.
local function fit(icons)
    if not icons then return 1 end
    local span = 32
    for _, icon in ipairs(icons) do
        if icon.scale and not icon.floating then
            local width = (icon.icon_size or 64) * icon.scale
            if width > 32 or icon.icon == "__Bio_Industries_2__/graphics/icons/biomass.png" then
                local shift = icon.shift
                local x = shift and (shift.x or shift[1]) or 0
                local y = shift and (shift.y or shift[2]) or 0
                span = math.max(span, width + 2 * math.max(math.abs(x), math.abs(y)))
            end
        end
    end
    return 32 / span
end

local function geometry(source, layered, factor)
    local file, size = source.icon, source.icon_size or 64
    if not file or size <= 0 or size > 4096 then return end
    -- Scalar item/entity fields such as tint, shift or scale are not IconData.
    local tint = layered and source.tint or nil
    local shift = layered and source.shift
    local x = shift and (shift.x or shift[1]) or 0
    local y = shift and (shift.y or shift[2]) or 0
    local scale = (layered and source.scale or 32 / size) * factor
    return file, size, scale, x * factor, y * factor, tint
end

-- A length-prefixed path and a channel mask make concatenated keys unambiguous.
-- An omitted channel is not an explicit zero; do not guess the engine's defaults.
local function fingerprint(file, size, scale, x, y, tint)
    if not file then return end
    if not tint then return string.pack("<s4ddddB", file, size, scale, x, y, 0) end
    local r, g, b, a = tint.r or tint[1], tint.g or tint[2], tint.b or tint[3], tint.a or tint[4]
    local mask = 16 + (r and 1 or 0) + (g and 2 or 0) + (b and 4 or 0) + (a and 8 or 0)
    return string.pack("<s4ddddBdddd", file, size, scale, x, y, mask, r or 0, g or 0, b or 0, a or 0)
end

local function layer(file, size, scale, x, y, tint)
    local sprite = {filename = file, size = size, scale = scale, flags = flags, tint = tint}
    if x ~= 0 or y ~= 0 then sprite.shift = {x / 32, y / 32} end
    return sprite
end

local aliases = 0
local function reuse(key)
    local path = by_art[key]
    if path then aliases = aliases + 1 end
    return path
end

function M.register(kind, prototype)
    local icons, name = prototype.icons, prototype.name
    if not (icons or prototype.icon) or name:find("[./]") then return end
    local sprite, key
    local factor = fit(icons)
    if icons and #icons > 1 then
        local keys = {}
        for i, icon in ipairs(icons) do
            keys[i] = fingerprint(geometry(icon, true, factor))
            if not keys[i] then return end -- never draw a partial icon
        end
        key = table.concat(keys)
        local existing = reuse(key)
        if existing then return existing end
        local layers = {}
        for i, icon in ipairs(icons) do layers[i] = layer(geometry(icon, true, factor)) end
        sprite = {layers = layers}
    else
        local file, size, scale, x, y, tint = geometry(icons and icons[1] or prototype, icons ~= nil, factor)
        if not file then return end
        key = fingerprint(file, size, scale, x, y, tint)
        local existing = reuse(key)
        if existing then return existing end
        sprite = layer(file, size, scale, x, y, tint)
    end
    sprite.type, sprite.name = "sprite", "ppa-pixel-" .. kind .. "-" .. name
    additions[#additions + 1] = sprite
    by_art[key] = sprite.name
    return sprite.name
end

function M.finish()
    if #additions > 0 then data:extend(additions) end
    log("[Paranoidal-PixelArt] unique world sprites: " .. #additions .. "; reused definitions: " .. aliases)
    by_art, additions = nil, nil -- data.raw and the published path maps own the result
end

return M
