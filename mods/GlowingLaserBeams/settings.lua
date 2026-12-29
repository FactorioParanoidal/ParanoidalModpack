local definitions = {{
  type = "bool-setting", name = "laserfix-doubletint",
  setting_type = "startup", default_value = true, order = "a",
}}

-- Stable startup IDs, order and fractional RGB values from existing profiles.
local defaults = {255, 0, 0, 128, 13, 13}
for index, channel in ipairs({"r", "g", "b", "glow-r", "glow-g", "glow-b"}) do
  definitions[#definitions + 1] = {
    type = "double-setting", name = "laserfix-" .. channel,
    setting_type = "startup", default_value = defaults[index],
    minimum_value = 0, maximum_value = 255, order = "a" .. (index + 1),
  }
end
data:extend(definitions)
