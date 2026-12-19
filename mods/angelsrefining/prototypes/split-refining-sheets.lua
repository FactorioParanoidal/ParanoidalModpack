-- The graphics dependency ships these animations as two layers, not a single PNG.
-- Paranoidal performs the same conversion later (after IC copies the original descriptors).
local paths = {
  ["__angelsrefininggraphics__/graphics/entity/clarifier/clarifier-base.png"] = {323,269,-21.5,-3},
  ["__angelsrefininggraphics__/graphics/entity/ore-sorting-facility/ore-sorting-facility-base.png"] = {340,381,7.5,-38.5},
  ["__angelsrefininggraphics__/graphics/entity/salination-plant/salination-plant-base.png"] = {375,408,22.5,-44},
}

local function split(node)
  if paths[node.filename] then
    local path = node.filename:sub(1, -5)
    if (node.frame_count or 1) == 1 then
      node.filename = path .. "-gfx-reference.png"
    else
      local base, animation = table.deepcopy(node), table.deepcopy(node)
      base.filename = path .. "-gfx-static.png"
      base.frame_count, base.line_length = 1, 1
      base.repeat_count = (node.frame_sequence and #node.frame_sequence or node.frame_count) * (node.repeat_count or 1)
      base.frame_sequence = nil
      animation.filename = path .. "-gfx-animation.png"
      local crop, shift, k = paths[node.filename], node.shift or {0, 0}, (node.scale or 1) / 32
      animation.width, animation.height = crop[1], crop[2]
      animation.shift = {shift[1]+crop[3]*k, shift[2]+crop[4]*k}
      for key in pairs(node) do node[key] = nil end
      node.layers = { base, animation }
    end
    return
  end
  for _, child in pairs(node) do
    if type(child) == "table" then split(child) end
  end
end

split(data.raw.furnace["angels-clarifier"])
for _, machine in pairs(data.raw["assembling-machine"]) do
  split(machine)
end
