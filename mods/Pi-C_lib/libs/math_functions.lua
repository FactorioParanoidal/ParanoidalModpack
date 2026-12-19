return function(mod_args, common)
  common = common or _ENV[mod_args.mod_shortname]
  local calc = {}
  local xy = common.position_components

  -- Signed degrees, with north at 0 as in the original steering interface.
  function calc.angle(a, b)
    local x1, y1 = xy(a)
    local x2, y2 = xy(b)
    return math.deg(math.atan2(y2 - y1, x2 - x1)) + 90
  end

  local function dimensions(box)
    local x1, y1 = xy(box.left_top or box[1])
    local x2, y2 = xy(box.right_bottom or box[2])
    return math.abs(x2 - x1), math.abs(y2 - y1)
  end

  function calc.box_size(box) return math.max(dimensions(box)) end
  function calc.box_width(box) return math.min(dimensions(box)) end

  local function distance_squared(a, b)
    local x1, y1 = xy(a)
    local x2, y2 = xy(b)
    local dx, dy = x1 - x2, y1 - y2
    return dx * dx + dy * dy
  end

  function calc.get_distance(a, b)
    return math.sqrt(distance_squared(a, b))
  end

  function calc.distance_exceeds(a, b, limit)
    return limit < 0 or distance_squared(a, b) > limit * limit
  end

  -- One-dimensional elastic collision. No diagnostics or conversions to km/h
  -- in the driving loop unless the caller enabled them.
  function calc.bounce_speeds(m1, v1, m2, v2)
    local total = m1 + m2
    if total == 0 then error("Суммарная масса не может быть нулевой!") end
    local p1, p2 = m1 * v1, m2 * v2
    local a = (p1 + 2 * p2 - m2 * v1) / total
    local b = (p2 + 2 * p1 - m1 * v2) / total
    if common.is_debug then common.writeDebug("Скорости после столкновения: %s, %s", {a, b}) end
    return a, b
  end

  function calc.cap_speed(speed, max_speed)
    local limit = math.abs(max_speed)
    return math.max(-limit, math.min(limit, speed))
  end

  return calc
end
