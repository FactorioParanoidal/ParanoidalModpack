-- The liquid-fuel generators and heat sources are 3x3 with a pass-through
-- in the middle of each face. Oil boilers have a different single fuel inlet.
local function port(direction, x, y)
  return {flow_direction = "input-output", position = {x, y}, direction = direction}
end
return function()
  local d = defines.direction
  return {port(d.south, 0, 1), port(d.north, 0, -1), port(d.east, 1, 0), port(d.west, -1, 0)}
end
