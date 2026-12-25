local enabled, api = angelsmods.trigger.bio_pastes, angelsmods.functions
local function disable_unused(metal)
  if enabled[metal] then return end
  local name = "angels-paste-" .. metal
  api.hide(name)
  api.OV.disable_recipe(name)
end
for _, family in ipairs(require("prototypes.artifact-families")) do disable_unused(family.metal) end
-- Silver is available to other integrations but has no corresponding colour.
disable_unused("silver")
