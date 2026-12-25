minime.entered_file()
local characters = data.raw.character
local factor = minime.minime_character_scale
local scale = require("prototypes.scale")
minime.ignore_chars = minime.ignore_chars or minime.get_ignore_characters()

-- Keep copies in a local graph. A layer may be shared between many armor
-- animations and a prototype that explicitly opted out of resizing.
local scaled = {}
local function image(source)
  if type(source) ~= "table" then return source end
  if scaled[source] then return scaled[source] end
  local result = scale.copy(source)
  scaled[source] = result
  if source.layers then
    result.layers = image(source.layers)
  elseif source.filename or source.filenames or source.stripes then
    result.scale = (source.scale or 1) * factor
    result.shift = scale.vector(source.shift)
    if source.hr_version then result.hr_version = image(source.hr_version) end
  else
    -- AnimationVariations / sheet collections. Do not visit arbitrary private
    -- fields, frame offsets, tints or unrelated sprites in the prototype.
    for key, child in pairs(source) do
      if type(key) == "number" or key == "sheet" or key == "sheets" then
        result[key] = image(child)
      end
    end
  end
  return result
end

if factor ~= 1 then
  for _, corpse in pairs(data.raw["character-corpse"]) do
    if not corpse.minime_ignore_me then
      corpse.selection_box = scale.box(corpse.selection_box)
      corpse.picture = image(corpse.picture)
      corpse.pictures = image(corpse.pictures)
    end
  end
end

local animation_fields = {
  "idle", "idle_with_gun", "running", "running_with_gun", "mining_with_tool",
  "flipped_shadow_running_with_gun", "take_off", "landing", "idle_in_air",
  "idle_with_gun_in_air", "flying", "flying_with_gun",
}
local small_box = minime.get_startup_setting("minime_small-character-collision-box")
local mining = minime.get_startup_setting("minime_scale-reach_resource_distance")
local attack = minime.get_startup_setting("minime_scale-tool-attack-distance")
local alternative = false
for name, character in pairs(characters) do
  if not alternative and name:upper():find(minime.pattern, 1, true) then alternative = true end
  if not (minime.ignore_chars[name] or character.minime_ignore_me) then
    if small_box then character.collision_box = {{-0.1, -0.1}, {0.1, 0.1}} end
    if factor ~= 1 then
      character.selection_box = scale.box(character.selection_box)
      character.sticker_box = scale.box(character.sticker_box)
      if mining then character.reach_resource_distance = scale.length(character.reach_resource_distance) end
      if attack then character.tool_attack_distance = scale.length(character.tool_attack_distance or 1.5) end
      if character.animations then
        local levels = scale.copy(character.animations)
        for i, original in ipairs(character.animations) do
          local level = scale.copy(original)
          for _, key in ipairs(animation_fields) do level[key] = image(original[key]) end
          levels[i] = level
        end
        character.animations = levels
      end
    end
  end
end

if alternative then characters.character.localised_name = {"minime-misc.base-character"} end
minime.entered_file("leave")
