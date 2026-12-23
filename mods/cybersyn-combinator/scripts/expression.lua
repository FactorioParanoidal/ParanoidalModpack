local log = require("scripts.logger").expression
local ssub = string.sub

local expr = {}

local expr_vars = {
  k = 1000,
  K = 1000,
  m = 1000000,
  M = 1000000,
  g = 1000000000,
  G = 1000000000,
  b = 1000000000,
  B = 1000000000
}

--- @param input string?
--- @param fallback number?
--- @return number? nil while the expression is unfinished, unless the caller supplied a fallback
function expr.parse(input, fallback)
  if not input or not input:find("%S") then return fallback end

  if ssub(input, 1, 1) == "-" then
    input = "0" .. input
  end

  local success, result = pcall(helpers.evaluate_expression, input, expr_vars)

  if not success or type(result) ~= "number" or result ~= result or math.abs(result) == math.huge then
    log:debug("Незавершённое выражение: ", input)
    return fallback
  end

  return result
end

return expr
