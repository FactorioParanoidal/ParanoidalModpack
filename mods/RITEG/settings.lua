local mod_name = "__RITEG__"
data:extend({
  {
    type = "int-setting",
    name = require('RITEG-model').threshold,
    setting_type = "runtime-global",
    default_value = 25, -- standalone; the pack preset can override this default
    minimum_value = 0,
    maximum_value = 90,
    order = "ab",
  },
  {
    -- only does something with a mod that brings the freezing mechanic
    type = "bool-setting",
    name = mod_name .. "heating",
    setting_type = "startup",
    default_value = true,
    order = "ba",
  }
})
