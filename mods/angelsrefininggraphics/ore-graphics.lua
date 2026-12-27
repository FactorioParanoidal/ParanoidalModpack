-- The files and their frame layouts belong together. No prototype registration
-- here: Bob and Angel have different rules for reusing an existing particle.
local graphics = {}
local root = "__angelsrefininggraphics__/graphics/entity/"
local particle_root = root .. "ores-particle/ore-particle-"
local particle_sizes = { {5, 5}, {7, 5}, {6, 7}, {9, 8}, {5, 5}, {6, 4}, {7, 8}, {6, 5} }

local function sprite(path, size, tint)
  return {
    filename = path, priority = "extra-high", tint = tint,
    width = size[1], height = size[2], frame_count = 1,
  }
end

function graphics.particle(name, tint)
  local pictures, shadows = {}, {}
  for i, size in ipairs(particle_sizes) do
    pictures[i] = sprite(particle_root .. i .. ".png", size, tint)
    shadows[i] = sprite(particle_root .. "shadow-" .. i .. ".png", size)
  end
  return {type = "optimized-particle", name = name, life_time = 180, pictures = pictures, shadows = shadows}
end

local patches = { {"fissure", 256, 256}, {"gas", 64, 64}, {"liquid", 75, 61} }
local function patch(input, spec, glow)
  local sheet = {
    filename = root .. "patches/" .. spec[1] .. (glow and "-glow.png" or ".png"),
    tint = input.tint, priority = "extra-high", width = spec[2], height = spec[3],
    frame_count = 4, variation_count = 1,
  }
  if glow then sheet.blend_mode, sheet.flags = "additive-soft", {"light"} end
  return {sheet = sheet}
end

local function ore(input, index, glow)
  local sheet = {
    filename = root .. "ores/ore-" .. (10 + index) .. (glow and "-hr-glow.png" or ".png"),
    priority = "extra-high", tint = input.tint, width = 128, height = 128, line_length = 8,
    frame_count = input.frame_count, variation_count = input.variation_count, scale = 0.5,
  }
  if glow then sheet.blend_mode, sheet.flags = "additive", {"light"} end
  return {sheet = sheet}
end

local function counts(input)
  if input.infinite == true then
    input.frame_count, input.variation_count = 16, 4
  else
    input.frame_count, input.variation_count = 8, 8
  end
end

function graphics.stages(input, standalone)
  local index = input.sheet
  if input.type == "item" then
    counts(input)
    if input.get then return table.deepcopy(data.raw.resource[input.get].stages) end
    if type(index) == "number" and index >= 1 and index <= 12 and index % 1 == 0 then
      if index == 9 and settings.startup["angels-tryptophobia-friendly-stiratite"].value == true then index = 1 end
      return ore(input, index)
    end
  elseif input.type == "fluid" then
    if patches[index] then return patch(input, patches[index]) end
  else
    return
  end
  -- Infinite Ores on its own accepts a complete stages object. Refining
  -- accepts just the inner sheet. Both keep the caller's table by reference.
  if type(index) == "table" then return standalone and index or {sheet = index} end
end

-- Animation period, deviation, darkness multiplier, minimum and maximum alpha.
local default_glow = {4, 0.8, 3, 0.3, 0.7}
local fissure_glow = {6, 1, 3, 0.3, 0.6}
local ore_glow = {
  {3.5, 0.7, 3, 0.3, 0.8}, {5, 0.75, 3, 0.1, 0.4}, {3.5, 0.7, 3, 0.3, 0.8},
  {5, 1, 3.6, 0.2, 0.3}, {5, 1, 3.6, 0.2, 0.3}, {4, 1, 2, 0.2, 0.3},
  {2, 1, 3, 0.2, 0.3}, {4, 1, 3, 0.2, 0.3},
}

local function set_glow(input, spec)
  input.gfx_ani_per, input.gfx_ani_dev, input.gfx_dark_mul = spec[1], spec[2], spec[3]
  input.gfx_alpha_min, input.gfx_alpha_max = spec[4], spec[5]
end

function graphics.glow(input, standalone)
  if input.glow ~= true then
    input.gfx_ani_per, input.gfx_ani_dev, input.gfx_dark_mul = nil, nil, nil
    input.gfx_alpha_min, input.gfx_alpha_max = nil, nil
    return
  end
  local index = input.sheet
  if input.type == "item" then
    local parent = input.get and data.raw.resource[input.get]
    if parent then
      local sheet = parent.stages.sheet
      input.frame_count, input.variation_count = sheet.frame_count, sheet.variation_count
    elseif standalone or not (input.frame_count and input.variation_count) then
      counts(input)
    end
    local spec = ore_glow[index]
    if not spec then return end
    set_glow(input, index == 1 and input.glow_var ~= 1 and default_glow or spec)
    return ore(input, index, true)
  elseif input.type == "fluid" and index == 1 then
    set_glow(input, input.glow_var == 1 and fissure_glow or default_glow)
    return patch(input, patches[1], true)
  end
end

-- Ground variants, not the inventory icon. Raw bobmonium also uses the
-- crushed artwork. Every variation owns its tint for later reskin passes.
local crushed_tints = {
  {60 / 255, 84 / 255, 116 / 255}, {0.55, 0.51, 0.30}, {0.42, 0.71, 0.86},
  {0.75, 0.75, 0.75}, {0.68, 0.18, 0.16}, {0.75, 0.5, 0.25},
  stone = {164 / 255, 164 / 255, 164 / 255},
}
function graphics.ground_pictures(index, crushed)
  local color = (crushed or index == 6) and crushed_tints[index]
  local name = color and "crushed" or "angels-ore" .. index
  local stem = "__angelsrefininggraphics__/graphics/icons/" .. name .. "/" .. name .. "-"
  local pictures = {}
  for i = 1, 8 do
    local picture = {size = 64, filename = stem .. i .. ".png", scale = 0.5}
    if color then picture.tint = {r = color[1], g = color[2], b = color[3]} end
    pictures[i] = picture
  end
  return pictures
end

return graphics
