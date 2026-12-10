data:extend({
  {
    type = "noise-function",
    name = "angels_value_optimal_with_range",
    parameters = { "value", "optimal", "range", "max_range" },
    -- Mirror the original left taper; max_range must be greater than range.
    expression = "clamp(1 - (abs(value - optimal) - range) * (2 / (max_range - range)), 0, 1)",
  },
})
