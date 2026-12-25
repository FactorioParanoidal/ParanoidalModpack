require("__core__.lualib.sound-util")

-- Pass the volume to core up front: omitting it asks for a min/max volume range.
return function(root, distance)
  local directory = root .. "/sound/"
  return function(name, path, count, volume, max_count, speed)
    return {
      type = "sound", name = name, category = "game-effect",
      variations = make_sound_variations{
        filename = directory .. path, number_of_variations = count, volume = volume,
        min_speed = speed and speed[1], max_speed = speed and speed[2]
      },
      audible_distance_modifier = distance,
      aggregation = {max_count = max_count or 1, remove = true, count_already_playing = true}
    }
  end
end
