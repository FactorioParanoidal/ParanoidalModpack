-- Only lengths scale with character size. Preserve the input representation
-- and never mutate vectors shared with another prototype.
local factor = minime.minime_character_scale
local scale = {}

function scale.copy(source)
  local result = {}
  for key, value in pairs(source) do result[key] = value end
  return setmetatable(result, getmetatable(source))
end

function scale.vector(value)
  if type(value) ~= "table" then return value end
  if value.x and value.y then return {x = value.x * factor, y = value.y * factor} end
  if value[1] and value[2] then return {value[1] * factor, value[2] * factor} end
  return value
end

function scale.box(box)
  if not box then return end
  if box.left_top then
    return {left_top = scale.vector(box.left_top), right_bottom = scale.vector(box.right_bottom),
      orientation = box.orientation}
  end
  return {scale.vector(box[1]), scale.vector(box[2]), box[3]}
end

function scale.length(value)
  if type(value) == "number" then return value * factor end
  return value
end

return scale
