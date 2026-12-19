local effects = require('__mferrari_lib__/prototypes/atomic-effects')

local function register(name, radius, action, label)
  data:extend({{
    type = 'explosion', name = name, localised_name = label, flags = {'not-on-map'},
    animations = table.deepcopy(data.raw.explosion['nuke-explosion'].animations),
    light = {intensity = 1, size = 30 + radius, color = {r=1, g=1, b=1}},
    sound = {
      aggregation = {max_count = 1, remove = true},
      variations = {
        {filename = '__base__/sound/fight/large-explosion-1.ogg', volume = 1.25},
        {filename = '__base__/sound/fight/large-explosion-2.ogg', volume = 1.25}
      }
    },
    created_effect = action
  }})
end

register('atomic-explosion', 40, effects.detonation(false))

function make_custom_nuke(name, radius)
  register(name, radius, effects.death(radius), {'item-name.atomic-bomb'})
end
make_custom_nuke('small-atomic-explosion', 10)
