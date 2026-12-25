--- Additional mathematical utilities.
--- ```lua
--- local flib_math = require("__flib__.math")
--- ```
--- @class flib_math
local flib_math = {}

--- Multiply by degrees to convert to radians.
--- ```lua
--- local rad = 1 x flib_math.deg_to_rad -- 0.0174533
--- ```
flib_math.deg_to_rad = math.pi / 180 --- @type number

--- Multiply by radians to convert to degrees.
---
--- ```lua
--- local deg = 1 x flib_math.rad_to_deg -- 57.2958
--- ```
flib_math.rad_to_deg = 180 / math.pi --- @type number

--- Radians per full turn.
flib_math.radian = 2 * math.pi

flib_math.max_double = 0X1.FFFFFFFFFFFFFP+1023
flib_math.min_double = -0X1.FFFFFFFFFFFFFP+1023
flib_math.max_int8 = 127 --- 127
flib_math.min_int8 = -128 --- -128
flib_math.max_uint8 = 255 --- 255
flib_math.max_int16 = 32767 --- 32,767
flib_math.min_int16 = -32768 --- -32,768
flib_math.max_uint16 = 65535 --- 65,535
flib_math.max_int = 2147483647 --- 2,147,483,647
flib_math.min_int = -2147483648 --- -2,147,483,648
flib_math.max_uint = 4294967295 --- 4,294,967,295
flib_math.max_int53 = 0x1FFFFFFFFFFFFF --- 9,007,199,254,740,991
flib_math.min_int53 = -0x20000000000000 --- -9,007,199,254,740,992

--- Round a number to the nearest multiple of divisor.
--- Defaults to nearest integer if divisor is not provided.
---
--- From [lua-users.org](http://lua-users.org/wiki/SimpleRound).
--- @param num number
--- @param divisor? number `num` will be rounded to the nearest multiple of `divisor` (default: 1).
--- @return number
function flib_math.round(num, divisor)
  divisor = divisor and math.abs(divisor) or 1
  if num >= 0 then
    return math.floor((num / divisor) + 0.5) * divisor
  else
    return math.ceil((num / divisor) - 0.5) * divisor
  end
end

--- Ceil a number to the nearest multiple of divisor.
--- @param num number
--- @param divisor? number `num` will be ceiled to the nearest multiple of `divisor` (default: 1).
function flib_math.ceiled(num, divisor)
  if divisor then
    divisor = math.abs(divisor)
    return math.ceil(num / divisor) * divisor
  end
  return math.ceil(num)
end

--- Floor a number to the nearest multiple of divisor.
--- @param num number
--- @param divisor? number `num` will be floored to the nearest multiple of `divisor` (default: 1).
function flib_math.floored(num, divisor)
  if divisor then
    divisor = math.abs(divisor)
    return math.floor(num / divisor) * divisor
  end
  return math.floor(num)
end

-- Avoid pushing every member onto the Lua stack. The combined queries
-- need both bounds but only one traversal, including for large datasets.
local function extrema(set)
  local lo = assert(set[1], "Для вычисления границ требуется непустой массив.")
  local hi = lo
  for i = 2, #set do
    local value = set[i]
    if value < lo then lo = value elseif value > hi then hi = value end
  end
  return lo, hi
end

--- Returns the argument with the maximum value from a set.
--- @param set number[]
--- @return number
function flib_math.maximum(set)
  local _, hi = extrema(set)
  return hi
end

--- Returns the argument with the minimum value from a set.
--- @param set number[]
--- @return number
function flib_math.minimum(set)
  local lo = extrema(set)
  return lo
end

--- Calculate the sum of a set of numbers.
--- @param set number[]
--- @return number
function flib_math.sum(set)
  local sum = set[1] or 0
  for i = 2, #set do
    sum = sum + set[i]
  end
  return sum
end

--- Calculate the mean (average) of a set of numbers.
--- @param set number[]
--- @return number
function flib_math.mean(set)
  return flib_math.sum(set) / #set
end

--- Calculate the mean of the largest and the smallest values in a set of numbers.
--- @param set number[]
--- @return number
function flib_math.midrange(set)
  local lo, hi = extrema(set)
  return 0.5 * lo + 0.5 * hi
end

--- Calculate the range in a set of numbers.
--- @param set number[]
--- @return number
function flib_math.range(set)
  local lo, hi = extrema(set)
  return hi - lo
end

--- Clamp a number between minimum and maximum values.
--- @param x number
--- @param min? number default 0
--- @param max? number default 1
--- @return number
function flib_math.clamp(x, min, max)
  x = x == 0 and 0 or x -- Treat -0 as 0
  min, max = min or 0, max or 1
  return x < min and min or (x > max and max or x)
end

--- Return the signedness of a number as a multiplier.
--- @param x number
--- @return number
function flib_math.sign(x)
  return (x >= 0 and 1) or -1
end

--- Linearly interpolate between `num1` and `num2` by `amount`.
---
--- The parameter `amount` is clamped between `0` and `1`.
---
--- When `amount = 0`, returns `num1`.
---
--- When `amount = 1`, returns `num2`.
---
--- When `amount = 0.5`, returns the midpoint of `num1` and `num2`.
--- @param num1 number
--- @param num2 number
--- @param amount number
--- @return number
function flib_math.lerp(num1, num2, amount)
  if amount <= 0 then return num1 end
  if amount >= 1 then return num2 end
  if (num1 < 0) ~= (num2 < 0) then return num1 * (1 - amount) + num2 * amount end
  return num1 + (num2 - num1) * amount
end

return flib_math
