local util = require("__core__/lualib/util")
require("prototypes.infected-ship-wreck")
require("prototypes.infected-ship-nest")

-- Let alerts and combat sounds take priority over the city's quiet details.
local sounds = {}
for _, group in pairs(require("sound.city")) do
  for clip, volume in pairs(group) do
    sounds[#sounds + 1] = {
      type = "sound", name = "pd-ruins-city-" .. clip,
      filename = "__paranoidal-ruins__/sound/city/" .. clip .. ".wav",
      category = "game-effect", volume = volume, priority = 175,
      aggregation = {max_count = 1, remove = true, count_already_playing = true},
    }
  end
end
-- Up to fourteen intersections flash together. Preserve the stock animation
-- and smoke but leave the single local discharge to the hall, not each flash.
local flash = util.copy(data.raw.explosion.explosion)
flash.name, flash.sound = "pd-ruins-city-flash", nil
sounds[#sounds + 1] = flash
data:extend(sounds)

-- The ruins force "AbandonedRuins:enemy" is drawn in the enemy colour.
local constants = data.raw["utility-constants"]["default"]
constants.default_other_force_color = util.copy(constants.default_enemy_force_color)

data:extend({
  {
    type = "custom-input", name = "pd-relic-action", key_sequence = "CONTROL + J", action = "lua"
  }, {
    type = "selection-tool",
    name = "ruins-claim-tool",
    icon = "__paranoidal-ruins__/graphics/icons/ruins-claim-tool.png",
    icon_size = 64,
    small_icon = "__paranoidal-ruins__/graphics/icons/ruins-claim-tool.png",
    small_icon_size = 64,
    stack_size = 1,
    select = {
      border_color = {1, 1, 1},
      mode = {"buildable-type", "not-same-force", "friend"},
      cursor_box_type = "train-visualization",
    },
    alt_select = {
      border_color = {1, 1, 1},
      mode = {"any-entity", "not-same-force", "friend"},
      cursor_box_type = "train-visualization",
    },
    always_include_tiles = true,
    flags = {"only-in-cursor", "spawnable"}
  }, {
    type = "shortcut",
    name = "ruins-claim-tool",
    action = "spawn-item",
    icon = "__paranoidal-ruins__/graphics/icons/ruins-claim-tool-shortcut.png",
    icon_size = 32,
    small_icon = "__paranoidal-ruins__/graphics/icons/ruins-claim-tool-shortcut.png",
    small_icon_size = 32,
    item_to_spawn = "ruins-claim-tool",
    associated_control_input = "ruins-claim-tool"
  }, {
    type = "custom-input",
    name = "ruins-claim-tool",
    key_sequence = "SHIFT + C",
    action = "spawn-item",
    item_to_spawn = "ruins-claim-tool"
  }
})
