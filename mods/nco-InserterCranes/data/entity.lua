local util = require("util")
local max_hand = tonumber(settings.startup["nco-inserter-cranes-max-stack-size-bonus"].value)

-- Standalone profile; Paranoidal applies its colour-specific values in
-- zzzparanoidal/tweaks/entity/inserter-cranes.lua after all sources exist.
local function performance(entity, wide, forced_ips)
  local old_hand = 1 + (entity.stack_size_bonus or 0)
  if entity.uses_inserter_stack_size_bonus ~= false then
    old_hand = old_hand + (entity.bulk and 11 or 2)
  end
  local multiplier = wide and 16 or 4.5
  local ips = forced_ips or multiplier * (entity.rotation_speed * 60 * old_hand)
  -- Rounding a slow provider to zero must not create zero or infinite speeds.
  local hand = math.min(max_hand, math.max(25, math.floor(ips / 25 + 0.5) * 25))
  local speed = math.max(1, math.floor(10000 * (ips / hand) / 60)) / 10000
  local factor = (hand / max_hand) * (entity.rotation_speed / speed) * multiplier * 1.75
  for _, key in ipairs({"energy_per_movement", "energy_per_rotation"}) do
    local energy = entity[key]
    if energy then entity[key] = string.format("%dJ", math.ceil(util.parse_energy(energy) * factor / 5) * 5) end
  end
  entity.rotation_speed, entity.extension_speed = speed, speed
  entity.bulk, entity.uses_inserter_stack_size_bonus = false, true
  entity.stack_size_bonus = hand - 3 -- one base item plus two ordinary research levels
end

local function scale_sprite(sprite, scale, seen)
  if not sprite or seen[sprite] then return end
  seen[sprite] = true
  if sprite.layers then
    for _, layer in ipairs(sprite.layers) do scale_sprite(layer, scale, seen) end
  else
    sprite.scale = (sprite.scale or 1) * scale
  end
end

local function platform(picture, wide, seen)
  if not picture then return end
  local sheets = picture.sheets
  if picture.sheet then
    sheets = {picture.sheet}
    picture.sheet, picture.sheets = nil, sheets
  end
  if sheets then
    for _, sheet in ipairs(sheets) do scale_sprite(sheet, 1.8, seen) end
    if wide then
      table.insert(sheets, 1, {
        filename = "__nco-InserterCranes__/graphics/ground_texture_4way.png",
        priority = "extra-high", width = 384, height = 384, scale = 0.5,
      })
    end
  elseif picture.north or picture.east or picture.south or picture.west then
    for _, d in ipairs({"north", "east", "south", "west"}) do scale_sprite(picture[d], 1.8, seen) end
  else
    scale_sprite(picture, 1.8, seen)
  end
end

return function(source, name, wide, forced_ips)
  local entity = util.table.deepcopy(data.raw.inserter[source])
  entity.name = name
  entity.localised_name, entity.localised_description = nil, nil
  if entity.filter_count then entity.filter_count = math.min(5, entity.filter_count + 1) end
  entity.minable = {mining_time = 0.5, result = name}
  entity.placeable_by, entity.next_upgrade = nil, nil
  local half = wide and 3 or 1
  entity.collision_box = {{-half + 0.2, -0.8}, {half - 0.2, 0.8}}
  entity.selection_box = {{-half, -1}, {half, 1}}
  entity.tile_width, entity.tile_height = half * 2, 2
  entity.pickup_position = {0.5, -1.7}
  entity.insert_position = {-0.5, 1.7}
  entity.allow_custom_vectors = true
  entity.hand_size = 1.5
  performance(entity, wide, forced_ips)

  local seen = {}
  for _, part in ipairs({"base", "closed", "open"}) do
    local scale = part == "base" and 2 or (part == "open" and 1.5 or 1.25)
    for _, variant in ipairs({"picture", "shadow", "frozen"}) do
      scale_sprite(entity["hand_" .. part .. "_" .. variant], scale, seen)
    end
  end
  platform(entity.platform_picture, wide, seen)
  if entity.platform_picture_flipped ~= entity.platform_picture then
    platform(entity.platform_picture_flipped, wide, seen)
  end
  platform(entity.platform_frozen, false, seen)
  platform(entity.platform_frozen_flipped, false, seen)
  data:extend({entity})
end
