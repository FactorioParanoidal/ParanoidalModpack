local constants = {}
function constants.projectile_animation()
return {
    layers = {
        {
            filename = '__nanobots-refined-reforged__/graphics/entity/nano-projectile.png',
            priority = 'high',
            line_length = 4,
            width = 70,
            height = 70,
            frame_count = 8,
            frame_sequence = { 1, 3, 4, 2, 5, 7, 8, 6 },
            scale = 0.25
        },
        {
            filename = '__nanobots-refined-reforged__/graphics/entity/nano-projectile-shadow.png',
            priority = 'high',
            line_length = 4,
            width = 70,
            height = 45,
            frame_count = 8,
            frame_sequence = { 1, 3, 4, 2, 5, 7, 8, 6 },
            shift = {0.859375, 0.609375},
            scale = 0.25,
            draw_as_shadow = true
        }
    }
}
end

function constants.cloud_animation(scale)
    scale = scale or .4
    local pack = mods['zzzparanoidal'] ~= nil
    return {
        filename = pack and '__zzzparanoidal__/graphics/entity/cloud/cloud-45-frames.png'
            or '__base__/graphics/entity/smoke/smoke.png',
        priority = 'low',
        width = pack and 256 or 152,
        height = pack and 256 or 120,
        frame_count = pack and 45 or 60,
        animation_speed = 0.5,
        line_length = pack and 7 or 5,
        scale = scale,
        shift = {0.0, 0.75}
    }
end

function constants.impact_splat()
return {
    type = 'play-sound',
    play_on_target_position = true,
    max_distance = 100,
    sound = {
        priority = 100,
        audible_distance_modifier = 0.5,
        variations = { { filename = '__nanobots-refined-reforged__/sounds/splat1.ogg', volume = 0.2 },
                       { filename = '__nanobots-refined-reforged__/sounds/splat2.ogg', volume = 0.3 },
                       { filename = '__nanobots-refined-reforged__/sounds/splat3.ogg', volume = 0.5 },
                       { filename = '__nanobots-refined-reforged__/sounds/splat4.ogg', volume = 0.4 }},
        allow_random_repeat = true,
        aggregation = {max_count = 5, remove = true, count_already_playing = true, priority = "newest"}
    }
}
end

return constants
