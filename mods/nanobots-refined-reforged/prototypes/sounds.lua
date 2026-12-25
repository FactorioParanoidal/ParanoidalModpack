data:extend{{
    type = 'sound',
    name = 'nano-sound-complete',
    aggregation = {max_count = 1, remove = true, count_already_playing = true, priority = "oldest"},
    priority = 50,
    audible_distance_modifier = 0.1,
    filename = '__nanobots-refined-reforged__/sounds/din-ding.ogg'
}}

data:extend{{
    type = 'sound',
    name = 'nano-sound-error',
    aggregation = {max_count = 1, remove = true, count_already_playing = true, priority = "oldest"},
    priority = 50,
    audible_distance_modifier = 0.1,
    filename = '__nanobots-refined-reforged__/sounds/error-buzz.ogg'
}}