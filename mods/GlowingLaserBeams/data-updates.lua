-- Only retint the standard audible laser. A replacement head, tail or
-- central sheet must not leave the beam half recoloured on its old glow.
local target = data.raw.beam and data.raw.beam["laser-beam"]
local original = target and target.graphics_set
if not (original and original.beam) then return end
local vanilla = "__base__/graphics/entity/laser-turret/"
local path = "__GlowingLaserBeams__/graphics/"
local function tint(prefix)
  return {
    r = settings.startup[prefix .. "r"].value / 255,
    g = settings.startup[prefix .. "g"].value / 255,
    b = settings.startup[prefix .. "b"].value / 255,
  }
end
local double = settings.startup["laserfix-doubletint"].value
local function paint(sprite, part)
  local layers = sprite and sprite.layers
  if not layers then return false end
  local color, light = layers[1], layers[2]
  local source = vanilla .. "laser-" .. part
  if not (color and light and color.filename == source .. ".png" and light.filename == source .. "-light.png") then
    return false
  end
  if color.stripes or color.filenames or light.stripes or light.filenames then return false end
  color.filename = path .. "beam-" .. part .. "-color.png"
  color.tint = tint("laserfix-")
  light.filename = path .. (part == "end" and "beam-end-light.png" or "hr-laser-body-light.png")
  if double then light.tint = tint("laserfix-") end
  return true
end

local graphics = table.deepcopy(original)
local parts = graphics.beam
-- Some providers reuse the head as the body; detach each before editing.
local function painted(sprite, part)
  if not sprite then return end
  local copy = table.deepcopy(sprite)
  if paint(copy, part) then return copy end
end
parts.head = painted(original.beam.head, "body")
parts.tail = painted(original.beam.tail, "end")
local body = original.beam.body
if not (parts.head and parts.tail and body) then return end
if body.layers then
  parts.body = painted(body, "body")
  if not parts.body then return end
else
  if not body[1] then return end
  for i, sprite in ipairs(body) do
    parts.body[i] = painted(sprite, "body")
    if not parts.body[i] then return end
  end
end
for _, part in ipairs({"head", "tail", "body"}) do
  local sprite = graphics.ground and graphics.ground[part]
  if sprite and sprite.filename == vanilla .. "laser-ground-light-" .. part .. ".png" then
    sprite.tint = tint("laserfix-glow-")
  end
end
target.graphics_set = graphics
