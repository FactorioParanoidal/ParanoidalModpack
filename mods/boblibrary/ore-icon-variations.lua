local icon_piece_sizes = {
  --1
  {
    {
      width = 29,
      height = 33,
    },
    {
      width = 32,
      height = 30,
    },
    {
      width = 23,
      height = 32,
    },
    {
      width = 19,
      height = 17,
    },
    {
      width = 25,
      height = 27,
    },
    {
      width = 28,
      height = 28,
    },
    {
      width = 21,
      height = 25,
    },
    {
      width = 26,
      height = 28,
    },
    {
      width = 30,
      height = 25,
    },
    {
      width = 32,
      height = 26,
    },
    {
      width = 27,
      height = 28,
    },
    {
      width = 21,
      height = 22,
    },
    {
      width = 13,
      height = 15,
    },
    {
      width = 14,
      height = 16,
    },
    {
      width = 23,
      height = 27,
    },
  },
  --2
  {
    {
      width = 13,
      height = 21,
    },
    {
      width = 20,
      height = 16,
    },
    {
      width = 33,
      height = 23,
    },
    {
      width = 17,
      height = 21,
    },
    {
      width = 31,
      height = 28,
    },
    {
      width = 20,
      height = 31,
    },
    {
      width = 36,
      height = 28,
    },
    {
      width = 20,
      height = 20,
    },
    {
      width = 14,
      height = 17,
    },
    {
      width = 24,
      height = 23,
    },
    {
      width = 24,
      height = 20,
    },
    {
      width = 21,
      height = 25,
    },
    {
      width = 19,
      height = 19,
    },
    {
      width = 17,
      height = 16,
    },
    {
      width = 43,
      height = 34,
    },
    {
      width = 35,
      height = 41,
    },
    {
      width = 38,
      height = 36,
    },
    {
      width = 46,
      height = 29,
    },
  },
  --3
  {
    {
      width = 29,
      height = 29,
    },
    {
      width = 24,
      height = 22,
    },
    {
      width = 29,
      height = 24,
    },
    {
      width = 44,
      height = 32,
    },
    {
      width = 41,
      height = 33,
    },
    {
      width = 29,
      height = 36,
    },
    {
      width = 31,
      height = 29,
    },
    {
      width = 28,
      height = 23,
    },
    {
      width = 22,
      height = 23,
    },
    {
      width = 27,
      height = 24,
    },
    {
      width = 31,
      height = 27,
    },
    {
      width = 16,
      height = 16,
    },
    {
      width = 45,
      height = 30,
    },
  },
  --4
  {
    {
      width = 30,
      height = 33,
    },
    {
      width = 37,
      height = 29,
    },
    {
      width = 27,
      height = 31,
    },
    {
      width = 12,
      height = 13,
    },
    {
      width = 12,
      height = 11,
    },
    {
      width = 19,
      height = 19,
    },
    {
      width = 38,
      height = 24,
    },
    {
      width = 21,
      height = 17,
    },
    {
      width = 36,
      height = 33,
    },
    {
      width = 18,
      height = 20,
    },
    {
      width = 37,
      height = 32,
    },
    {
      width = 34,
      height = 43,
    },
    {
      width = 19,
      height = 15,
    },
    {
      width = 28,
      height = 33,
    },
    {
      width = 31,
      height = 21,
    },
    {
      width = 12,
      height = 11,
      -- Keep the sixteenth draw slot and its weight, sharing only its pixels.
      filename = "__boblibrary__/graphics/icons/ore/4/5.png",
    },
    {
      width = 25,
      height = 26,
    },
    {
      width = 23,
      height = 14,
    },
    {
      width = 11,
      height = 15,
    },
    {
      width = 31,
      height = 31,
    },
  },
  --5
  {
    {
      width = 25,
      height = 21,
    },
    {
      width = 20,
      height = 24,
    },
    {
      width = 26,
      height = 20,
    },
    {
      width = 29,
      height = 24,
    },
    {
      width = 22,
      height = 16,
    },
    {
      width = 26,
      height = 16,
    },
    {
      width = 32,
      height = 22,
    },
    {
      width = 16,
      height = 23,
    },
    {
      width = 25,
      height = 22,
    },
    {
      width = 27,
      height = 28,
    },
    {
      width = 33,
      height = 20,
    },
    {
      width = 19,
      height = 14,
    },
    {
      width = 21,
      height = 16,
    },
    {
      width = 19,
      height = 23,
    },
    {
      width = 16,
      height = 17,
    },
    {
      width = 19,
      height = 18,
    },
  },
}

local layer_shift_directions = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }

-- Draw exactly once per layer. Cache only the immutable filename, not the
-- prototype or its tint; callers can change returned layers independently.
local function pick_piece(kind)
  local pieces = icon_piece_sizes[kind]
  local index = math.random(#pieces)
  local piece = pieces[index]
  if not piece.filename then
    piece.filename = string.format("__boblibrary__/graphics/icons/ore/%d/%d.png", kind, index)
  end
  return piece.filename, piece.width, piece.height
end

function bobmods.lib.resource.get_random_icon_layer(kind, tint, layer)
  local filename, width, height = pick_piece(kind)
  local size = math.max(width, height)
  local direction = layer_shift_directions[layer]
  return {
    icon = filename,
    icon_size = size,
    tint = tint,
    scale = 0.5,
    shift = {
      (32 - width + size / 2) * direction[1] * 0.5,
      (32 - height + size / 2) * direction[2] * 0.5,
    },
  }
end

function bobmods.lib.resource.get_random_icon(type, tint)
  return {
    { icon = "__boblibrary__/graphics/icons/ore/blank.png", icon_size = 64, scale = 0.5 },
    bobmods.lib.resource.get_random_icon_layer(type, tint, 1),
    bobmods.lib.resource.get_random_icon_layer(type, tint, 2),
    bobmods.lib.resource.get_random_icon_layer(type, tint, 3),
    bobmods.lib.resource.get_random_icon_layer(type, tint, 4),
  }
end

function bobmods.lib.resource.get_icon_variation_layer(kind, tint, layer)
  local filename, width, height = pick_piece(kind)
  local direction = layer_shift_directions[layer]
  local x, y = 4, 4
  if width > 32 or height > 32 then
    -- Keep large pieces against the corner, overlapping in the middle.
    x, y = (32 - width / 2) / 4, (32 - height / 2) / 4
  end
  return {
    filename = filename,
    width = width,
    height = height,
    tint = tint,
    scale = 0.25,
    shift = util.by_pixel(x * direction[1], y * direction[2]),
  }
end

function bobmods.lib.resource.get_icon_variation_single(kind, tint)
  local filename, width, height = pick_piece(kind)
  local scale = math.min(32.0 / width, 32.0 / height, 1.0)
  return {
    filename = filename,
    width = width,
    height = height,
    tint = tint,
    scale = scale,
  }
end

function bobmods.lib.resource.get_icon_variation(type, tint)
  return {
    layers = {
      bobmods.lib.resource.get_icon_variation_layer(type, tint, 1),
      bobmods.lib.resource.get_icon_variation_layer(type, tint, 2),
      bobmods.lib.resource.get_icon_variation_layer(type, tint, 3),
      bobmods.lib.resource.get_icon_variation_layer(type, tint, 4),
    },
  }
end
