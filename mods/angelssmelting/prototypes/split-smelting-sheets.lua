-- Handle the five split sheets shipped by Angel's Smelting Graphics, including
-- leaves copied by dependent mixers and reintroduced during the Reskins data stage.
local source = "__angelssmeltinggraphics__/graphics/entity/"
local paths = { [source .. "pellet-press/pellet-press-base.png"] = true }
for _, stage in ipairs({ "animation", "idle-animation" }) do
  for _, suffix in ipairs({ "", "-flipped" }) do
    paths[source .. "induction-furnace/induction-furnace-" .. stage .. suffix .. ".png"] = true
  end
end

local seen = {}
local function replace(node)
  if seen[node] then return end
  seen[node] = true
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
      local shift, k = node.shift or {0, 0}, (node.scale or 1) / 32
      if path == source .. "pellet-press/pellet-press-base" then
        animation.width, animation.height = 173, 157
        animation.shift = {shift[1]+0.5*k, shift[2]+7*k}
      elseif path == source .. "induction-furnace/induction-furnace-idle-animation-flipped" then
        animation.width, animation.height = 273, 226
        animation.shift = {shift[1]+7.5*k, shift[2]-39*k}
      end
      for key in pairs(node) do node[key] = nil end
      node.layers = { base, animation }
    end
    return
  end
  for _, value in pairs(node) do
    if type(value) == "table" then replace(value) end
  end
end

for _, machine in pairs(data.raw["assembling-machine"]) do
  if machine.graphics_set then replace(machine.graphics_set) end
  if machine.graphics_set_flipped then replace(machine.graphics_set_flipped) end
end
