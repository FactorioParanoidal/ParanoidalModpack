data:extend({{
  type = "string-setting",
  name = "entity-origin-tooltip-mode",
  setting_type = "startup",
  default_value = "short",
  allowed_values = {"short", "id", "version", "off"},
  order = "a",
}, {
  type = "bool-setting",
  name = "paranoidal-tooltip-show-base",
  setting_type = "startup",
  default_value = false,
  order = "b",
}})
