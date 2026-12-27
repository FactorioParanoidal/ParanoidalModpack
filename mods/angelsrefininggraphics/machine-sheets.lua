-- Frame width, height, count, columns; optional motion rectangle in source
-- pixels. Each consumer chooses its own roots and stage. Merely requiring
-- this module does not load optional artwork or register any prototypes.
local sheets = {}
sheets.refining = {
  ["__angelsrefininggraphics__/graphics/entity/clarifier/clarifier-base.png"] = {374, 365, 64, 8, 4, 45, 323, 269},
  ["__angelsrefininggraphics__/graphics/entity/ore-sorting-facility/ore-sorting-facility-base.png"] = {449, 458, 40, 10, 62, 0, 340, 381},
  ["__angelsrefininggraphics__/graphics/entity/salination-plant/salination-plant-base.png"] = {484, 540, 36, 6, 77, 22, 375, 408},
}
sheets.flotation = {
  ["__angelsrefininggraphics__/graphics/entity/ore-floatation-cell/ore-flotation-cell-animation-idle.png"] = {166, 117, 32, 8, 4, 6, 158, 110},
}
sheets.smelting = {
  ["__angelssmeltinggraphics__/graphics/entity/pellet-press/pellet-press-base.png"] = {200, 199, 60, 10, 14, 28, 173, 157},
  ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-flipped.png"] = {288, 310, 36, 6, 15, 3, 273, 226},
  ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation.png"] = {288, 312, 36, 6},
  ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-flipped.png"] = {288, 310, 36, 6},
  ["__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation.png"] = {288, 312, 36, 6},
}
sheets.bioprocessing = {
  ["__angelsbioprocessinggraphics__/graphics/entity/bio-butchery/bio-butchery.png"] = {160, 160, 36, 6, 39, 81, 88, 30},
  ["__angelsbioprocessinggraphics__/graphics/entity/bio-processor/bio-processor.png"] = {224, 224, 25, 5, 40, 32, 147, 149},
  ["__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-biter.png"] = {288, 288, 16, 4, 41, 55, 209, 185},
}
sheets.refugium = {
  ["__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-fish.png"] = {288, 288, 49, 7, 37, 50, 166, 191},
  ["__angelsbioprocessinggraphics__/graphics/entity/bio-refugium/bio-refugium-puffer.png"] = {224, 256, 36, 6, 53, 28, 122, 158},
}

function sheets.describe(filename, spec)
  local stem = filename:sub(1, -5) .. "-gfx-"
  return {
    width = spec[1], height = spec[2], frames = spec[3], columns = spec[4],
    crop = spec[5] and {spec[5], spec[6], spec[7], spec[8]},
    static = stem .. "static.png", animation = stem .. "animation.png", reference = stem .. "reference.png",
  }
end

-- The two layers must not share nested properties with copied machines.
-- Only a newly constructed private animation may become the motion layer.
local function layers(node, source, repeats, private)
  local base = table.deepcopy(node)
  local motion = private and node or table.deepcopy(node)
  base.filename, base.frame_count, base.line_length = source.static, 1, 1
  base.repeat_count, base.frame_sequence = repeats, nil
  motion.filename = source.animation
  if source.crop then
    local x, y, w, h = table.unpack(source.crop)
    local shift, k = node.shift or {0, 0}, (node.scale or 1) / 32
    motion.width, motion.height = w, h
    motion.shift = {(shift.x or shift[1]) + (x + (w - source.width) / 2) * k,
                    (shift.y or shift[2]) + (y + (h - source.height) / 2) * k}
  end
  return {base, motion}
end

function sheets.refugium_animation(sheet)
  local source = sheets.describe(sheet.filename, sheets.refugium[sheet.filename])
  return {layers = layers(sheet, source, sheet.frame_count, true)}
end

function sheets.replace(node, source, repeats)
  local pair = layers(node, source, repeats)
  for key in pairs(node) do node[key] = nil end
  node.layers = pair
end

-- Standalone Angel mods run before the pack's IC-aware validation and use
-- narrower roots. Keep traversal state local to one pass, never to require.
function sheets.walker(profile, strict)
  local sources, seen = {}, {}
  for filename, spec in pairs(profile) do sources[filename] = sheets.describe(filename, spec) end
  local function visit(node)
    if type(node) ~= "table" or seen[node] then return end
    seen[node] = true
    local source = sources[node.filename]
    if not source then
      for _, child in pairs(node) do if type(child) == "table" then visit(child) end end
    elseif (node.frame_count or 1) == 1 then
      node.filename = source.reference
    else
      if strict then
        assert(node.width == source.width and node.height == source.height and node.frame_count == source.frames
          and node.line_length == source.columns, node.filename)
      end
      local cycle = node.frame_sequence and #node.frame_sequence or node.frame_count
      sheets.replace(node, source, cycle * (node.repeat_count or 1))
    end
  end
  return visit
end

function sheets.split_copies(raw, profile)
  local visit = sheets.walker(profile, true)
  for _, kind in ipairs({"assembling-machine", "generator", "furnace", "sprite", "spider-unit"}) do visit(raw[kind]) end
end

return sheets
