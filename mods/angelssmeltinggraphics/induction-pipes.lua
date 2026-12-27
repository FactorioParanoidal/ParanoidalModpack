-- Each bit corresponds to a real pipe layer in draw order, not a compass
-- direction. Frames 0..3 rotate a single port; 4 and 5 show opposite ports.
local pipes = {}
pipes.stem = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-"
pipes.prefix = pipes.stem .. "pipe-"
local directions = {"north", "east", "south", "west"}
local normal = {
  sides = {"north", "west", "east", "south"},
  masks = {"1000", "0010", "0001", "0100", "1001", "0110"},
}
local mirror = {
  sides = {"north", "east", "south", "west"},
  masks = {"1000", "0100", "0010", "0001", "1010", "0101"},
}
for _, layout in ipairs({normal, mirror}) do
  layout.frames = {}
  for i, mask in ipairs(layout.masks) do layout.frames[mask] = i - 1 end
end

function pipes.frame(flipped, mask)
  local layout = flipped and mirror or normal
  return layout.frames[mask]
end

local function picture(side, connected, suffix)
  local path = pipes.prefix .. (connected and "connected-" or "capped-") .. side
  return {layers = {
    util.sprite_load(path .. suffix, {priority = "high", scale = 0.5}),
    util.sprite_load(path .. "-shadow" .. suffix, {priority = "high", scale = 0.5, draw_as_shadow = true}),
  }}
end

local function view(layout, flipped, dual, first)
  local suffix = flipped and "-flipped" or ""
  local result = {always_draw = true, secondary_draw_order = first == 1 and -1 or nil}
  for i = 1, dual and 2 or 4 do
    local mask = layout.masks[dual and i + 4 or i]
    local layers = {
      picture(layout.sides[first], mask:sub(first, first) == "1", suffix),
      picture(layout.sides[first + 1], mask:sub(first + 1, first + 1) == "1", suffix),
    }
    if first == 3 then
      if i == 1 and not flipped then
        layers[3] = angelsmods.functions.get_vertical_pipe_shadow({2, -2})
      elseif i == 4 or (dual and i == 2) then
        layers[3] = angelsmods.functions.get_horizontal_pipe_shadow({-2, flipped and 2 or -2})
      end
    end
    result[directions[i] .. "_animation"] = {layers = layers}
  end
  if dual then
    result.south_animation = table.deepcopy(result.north_animation)
    result.west_animation = table.deepcopy(result.east_animation)
  end
  return result
end

function pipes.views(flipped, dual)
  local layout = flipped and mirror or normal
  return view(layout, flipped, dual, 1), view(layout, flipped, dual, 3)
end

return pipes
