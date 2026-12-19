-- Also used by AbandonedRuins-paranoidal. Each prototype owns its mask,
-- resistances and flags; wreck-standard.lua adds the final mining results.
local config = require("shipwreck-config")
local root = "__zzzparanoidal-start-bnl__/graphics/entity/aai-ship-wreck/"
local icons = "__base__/graphics/icons/crash-site-spaceship-wreck-"

local function box(x, y)
    return {{-x, -y}, {x, y}}
end

local function wreck(kind, name, icon, order, health, blocking)
    return {
        type = kind,
        name = name,
        icon = icons .. icon .. ".png",
        icon_size = 64,
        flags = blocking and {"placeable-neutral"} or {"placeable-neutral", "placeable-off-grid", "not-on-map"},
        subgroup = "wrecks",
        order = "d[remnants]-d[ship-wreck]-" .. order,
        max_health = health,
        minable = {mining_time = config.mining_time},
        resistances = {
            {type = "fire", percent = 100},
            {type = "explosion", percent = 50},
            {type = "impact", percent = 50},
        },
        collision_mask = {layers = blocking and {player = true, object = true} or {item = true}},
    }
end

local function picture(stem, width, height, shift)
    return {filename = root .. stem .. ".png", width = width, height = height, shift = shift}
end

local function big(i, icon, order, collision, selection, width, height, shift)
    local stem = "big-ship-wreck-" .. i
    local p = wreck("container", "aai-" .. stem, "big-" .. icon, "a[big]-" .. order, 300, true)
    p.inventory_type, p.inventory_size = "normal", 3
    p.collision_box, p.selection_box = collision, selection
    p.picture = picture(stem, width, height, shift)
    return p
end

local function medium(i, order, width, height, shift)
    local stem = "medium-ship-wreck-" .. i
    local p = wreck("container", "aai-" .. stem, "medium-" .. i, "b[medium]-" .. order, 200, false)
    p.inventory_size = 1
    p.collision_box, p.selection_box = box(0.1, 0.1), box(1.5, 1.2)
    p.picture = picture(stem, width, height, shift)
    return p
end

local small = wreck("simple-entity", "aai-small-ship-wreck", "small-1", "c[small]-a", 100, false)
small.collision_box, small.selection_box = box(0.7, 0.7), box(1.3, 1.1)
small.render_layer = "object"
small.pictures = {}
for i, frame in ipairs({
    {"a", 65, 68}, {"b", 109, 67}, {"c", 63, 54}, {"d", 82, 67}, {"e", 78, 75, {0.3, -0.2}},
    {"f", 58, 35}, {"g", 80, 72}, {"h", 79, 54}, {"i", 56, 55},
}) do
    small.pictures[i] = picture("small-ship-wreck-" .. frame[1], frame[2], frame[3], frame[4])
end

data:extend({
    big(1, 2, "a", box(1.8, 1.5), box(2.7, 1.5), 256, 212, {0.7, 0}),
    big(2, 2, "b", box(1.4, 1.2), box(2, 1.5), 164, 129, {-0.5, 0.6}),
    big(3, 1, "c", box(0.8, 0.8), box(2, 1.5), 165, 131),
    medium(1, "a", 120, 85),
    medium(2, "b", 126, 107, {0.3, 0.1}),
    small,
})
