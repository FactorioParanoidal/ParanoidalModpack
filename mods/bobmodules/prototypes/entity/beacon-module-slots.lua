-- Every pair is a left and a right socket. Pixel offsets are shared by all
-- art styles; the sprites, layer tables and shifts are private to each slot.
local layouts = {
  [2] = {{0, 0}, {0, 0}},
  [4] = {{-3, -2.5}, {-8.5, -5.5}, {12, 5}, {2, 5}},
  [6] = {{-10.5, -11}, {7.5, -2}, {-1.5, 7}, {-11, -6.5}, {17, 3}, {4.5, 8, pad = true}},
}
local slots = "__bobmodules__/graphics/entity/beacon/slots/"
local shapes = {
  -- width, height, anchor x, anchor y
  {body = {50, 66, -16, 14.5}, mask = {36, 32, -17, 15}, lights = {26, 22, -18.5, 13}, glow = {56, 42, -18, 13}},
  {body = {46, 44, 19, -12}, mask = {36, 28, 20.5, -12}, lights = {24, 16, 21.5, -15.5}, glow = {66, 46, 22, -16}},
}
local vanilla_lights = {{26, 12, -18.5, 13}, {24, 14, 22, -15.5}}
local vanilla_right_mask = {36, 26, 20.5, -12}

local function socket(side, offset, style, levels, god)
  local shape = shapes[side]
  local vanilla = style == "vanilla"
  local directory = vanilla and "__base__/graphics/entity/beacon/"
    or slots .. (god and "god-modules" or levels .. "-lights") .. "/" .. side .. "/"
  local function picture(part, geometry, variations)
    -- All God styles use the base box; only the body and lights vary.
    local stem = god and (part == "mask-box" and "base" or god) or "beacon"
    return {
      filename = directory .. stem .. "-module-" .. part .. "-" .. side .. ".png",
      line_length = variations, variation_count = variations, width = geometry[1], height = geometry[2],
      scale = 0.5, shift = util.by_pixel(geometry[3] + offset[1], geometry[4] + offset[2]),
    }
  end
  local mask = vanilla and side == 2 and vanilla_right_mask or shape.mask
  local lights = vanilla and vanilla_lights[side] or shape.lights
  local glow = picture("lights", shape.glow, levels)
  glow.draw_as_light = true
  local tint = god and "none" or "secondary"
  local layers = {
    {has_empty_slot = true, render_layer = "lower-object", pictures = picture("slot", shape.body, levels + 1)},
    {apply_module_tint = god and "none" or "primary", render_layer = "lower-object", pictures = picture("mask-box", mask, levels)},
    {apply_module_tint = tint, render_layer = "lower-object-above-shadow", pictures = picture("mask-lights", lights, levels)},
    {apply_module_tint = tint, pictures = glow},
  }
  if offset.pad then
    -- Preserve the interleaved draw order of the sixth socket.
    table.insert(layers, 1, {pictures = {filename = "__core__/graphics/empty.png", priority = "high",
      size = 1, line_length = 1, variation_count = 1}})
  end
  return layers
end

local function visualisation(layout, style, levels, god)
  local pictures = {}
  for index, offset in ipairs(layout) do
    pictures[index] = socket(2 - index % 2, offset, style, levels, god)
  end
  return {art_style = style, use_for_empty_slots = style == "vanilla", tier_offset = 0, slots = pictures}
end

for _, name in ipairs({"beacon", "bob-beacon-2", "bob-beacon-3"}) do
  local beacon = data.raw.beacon[name]
  local layout = layouts[beacon.module_slots]
  if layout then
    local styles = beacon.graphics_set.module_visualisations
    -- The unshifted two-slot vanilla style belongs to Base, including its light layers.
    if #layout ~= 2 then styles[1] = visualisation(layout, "vanilla", 3) end
    styles[#styles + 1] = visualisation(layout, "bob-5-lights", 5)
    for _, variant in ipairs({"base", "productivity", "quality"}) do
      styles[#styles + 1] = visualisation(layout, "bob-god-" .. variant, 1, variant)
    end
  end
end
