-- The personal, vehicle and Warfare lasers address the same six beams.
-- Rifle ammunition has separate prototypes and adds the Base red (ruby) lens.
local M = {}
local vanilla = "__base__/graphics/entity/laser-turret/"
local lenses = {
  {id = "glass",    ammo = 75,  glow = {r = 0.7,  g = 0.7,  b = 0.7}, tint = {r = 0.8, g = 0.8, b = 0.8}},
  {id = "ruby",     ammo = 100, glow = {r = 0.5,  g = 0.05, b = 0.05}, ammo_only = true},
  {id = "sapphire", ammo = 110, glow = {r = 0.35, g = 0.6,  b = 0.85}, coloured = true},
  {id = "emerald",  ammo = 120, glow = {r = 0.36, g = 0.84, b = 0.34}, coloured = true},
  {id = "amethyst", ammo = 130, glow = {r = 0.67, g = 0.44, b = 0.93}, coloured = true},
  {id = "topaz",    ammo = 140, glow = {r = 0.85, g = 0.83, b = 0.4}, coloured = true},
  {id = "diamond",  ammo = 150, glow = {r = 0.8,  g = 0.8,  b = 0.8}},
}

-- Head and body have the same source but not the same mutable tables.
-- The tail sheet is vertical and uses a different origin on both layers.
function M.graphics(paths)
  local function layer(ending, light)
    local part = ending and "end" or "body"
    local sprite = {frame_count = 8, animation_speed = 0.5, scale = 0.5}
    if ending then
      sprite.width, sprite.height, sprite.shift = 110, 62, util.by_pixel(11.5, 1)
    else
      sprite.width, sprite.height, sprite.line_length = 64, 12, 8
    end
    if light then
      sprite.filename = paths.light .. "laser-" .. part .. "-light.png"
      sprite.flags, sprite.draw_as_light = {"light"}, true
    else
      sprite.filename = paths.color .. "laser-" .. part .. (paths.suffix or "") .. ".png"
      sprite.blend_mode = "additive"
      if paths.tint then sprite.tint = table.deepcopy(paths.tint) end
      if paths.flags then sprite.flags = table.deepcopy(paths.flags) end
    end
    return sprite
  end
  local function beam(ending)
    return {layers = {layer(ending, false), layer(ending, true)}}
  end
  local function ground(part, offset)
    return {
      filename = paths.light .. "laser-ground-light-" .. part .. ".png",
      tint = table.deepcopy(paths.glow), flags = {"light"}, draw_as_light = true,
      width = offset and 256 or 64, height = 256, line_length = 1, repeat_count = 8,
      shift = offset and {offset, 0} or nil, scale = 0.5, animation_speed = 0.5,
    }
  end
  return {
    beam = {head = beam(false), tail = beam(true), body = beam(false)},
    ground = {head = ground("head", -1), tail = ground("tail", 1), body = ground("body")},
  }
end

local function laser_sound()
  return {
    sound = {category = "weapon", filename = "__base__/sound/fight/laser-beam.ogg",
      volume = 0.75, modifiers = volume_multiplier("main-menu", 2.5)},
    max_sounds_per_prototype = 1,
  }
end

function M.each(ammo, callback)
  for _, lens in ipairs(lenses) do
    if ammo or not lens.ammo_only then
      callback("bob-laser-beam-" .. lens.id .. (ammo and "-ammo" or ""), lens.id, lens)
    end
  end
end

function M.register(root, rifle, sound)
  local entries = {}
  local function add(ammo)
    M.each(ammo, function(name, id, lens)
      if data.raw.beam and data.raw.beam[name] then return end
      entries[#entries + 1] = {
        type = "beam", name = name, flags = {"not-on-map"}, hidden = true,
        width = 0.5, damage_interval = 20, random_target_offset = true,
        action = {
          type = "direct", action_delivery = {
            type = "instant", target_effects = {
              {type = "damage", damage = {amount = ammo and lens.ammo or 10, type = "laser"}},
            },
          },
        },
        graphics_set = M.graphics({
          color = id == "ruby" and vanilla or root, light = vanilla,
          suffix = lens.coloured and ("-" .. id) or "", glow = lens.glow, tint = lens.tint,
        }),
        working_sound = sound and table.deepcopy(sound) or laser_sound(),
      }
    end)
  end
  add(false)
  if rifle then add(true) end
  if #entries > 0 then data:extend(entries) end
end
return M
