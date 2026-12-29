-- Only retint the standard audible laser. A replacement head, tail or
-- central sheet must not leave the beam half recoloured on its old glow.
local target = data.raw.beam and data.raw.beam["laser-beam"]
local original = target and target.graphics_set
if not (original and original.beam) then return end
local vanilla = "__base__/graphics/entity/laser-turret/"
local path = "__GlowingLaserBeams__/graphics/"
local function supported(sprite, part)
  local layers = sprite and sprite.layers
  if not layers then return false end
  local color, light = layers[1], layers[2]
  local source = vanilla .. "laser-" .. part
  if not (color and light and color.filename == source .. ".png" and light.filename == source .. "-light.png") then
    return false
  end
  return not (color.stripes or color.filenames or light.stripes or light.filenames)
end

-- Reject a replacement layout before copying any part of it.
local beam = original.beam
local body = beam.body
if not (supported(beam.head, "body") and supported(beam.tail, "end") and body) then return end
if body.layers then
  if not supported(body, "body") then return end
else
  if not body[1] then return end
  for _, sprite in ipairs(body) do if not supported(sprite, "body") then return end end
end

-- Share the channel values, never the editable tint tables.
local function palette(prefix)
  local r = settings.startup[prefix .. "r"].value / 255
  local g = settings.startup[prefix .. "g"].value / 255
  local b = settings.startup[prefix .. "b"].value / 255
  return function() return {r=r, g=g, b=b} end
end
local tint = palette("laserfix-")
local double = settings.startup["laserfix-doubletint"].value
local function painted(sprite, part)
  local copy = table.deepcopy(sprite)
  local color, light = copy.layers[1], copy.layers[2]
  color.filename = path .. "beam-" .. part .. "-color.png"
  color.tint = tint()
  light.filename = path .. (part == "end" and "beam-end-light.png" or "hr-laser-body-light.png")
  if double then light.tint = tint() end
  return copy
end

local graphics = table.deepcopy(original)
local parts = graphics.beam
-- Some providers reuse the head as the body; detach each before editing.
parts.head = painted(beam.head, "body")
parts.tail = painted(beam.tail, "end")
if body.layers then
  parts.body = painted(body, "body")
else
  for i, sprite in ipairs(body) do parts.body[i] = painted(sprite, "body") end
end
local glow
for _, part in ipairs({"head", "tail", "body"}) do
  local sprite = graphics.ground and graphics.ground[part]
  if sprite and sprite.filename == vanilla .. "laser-ground-light-" .. part .. ".png" then
    glow = glow or palette("laserfix-glow-")
    sprite.tint = glow()
  end
end
target.graphics_set = graphics
