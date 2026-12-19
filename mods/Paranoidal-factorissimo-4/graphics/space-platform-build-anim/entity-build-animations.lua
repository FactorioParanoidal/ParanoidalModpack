local directory = "__Paranoidal-factorissimo-4__/graphics/space-platform-build-anim/"
local platform = mods["space-age"] and require("__space-age__/graphics/entity/space-platform-build-anim/entity-build-animations")

-- The local sheets have eight columns. Only the first four rows participate;
-- the build effect and the downstream atlas both expect exactly 32 steps.
local function layer(sheet, shadow)
    return util.sprite_load(directory .. sheet, {
        frame_count = 32, scale = 0.5, animation_speed = 0.5, draw_as_shadow = shadow,
    })
end

local function local_piece(sheet)
    return {
        top = { layers = { layer(sheet .. "-top") } },
        body = { layers = { layer(sheet), layer(sheet .. "-shadow", true) } },
    }
end

local animations = {}
local function add_piece(direction, sheet)
    local piece = platform and platform[direction] or local_piece(sheet)
    for _, part in ipairs({ "top", "body" }) do
        -- DLC definitions are shared; the local fallback already owns its layers.
        local animation = platform and table.deepcopy(piece[part]) or piece[part]
        animation.type = "animation"
        animation.name = "platform_entity_build_animations-" .. direction .. "-" .. part
        animations[#animations + 1] = animation
    end
end

add_piece("back_left", "back-L")
add_piece("back_right", "back-R")
add_piece("front_left", "front-L")
add_piece("front_right", "front-R")
data:extend(animations)
