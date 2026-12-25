local constants = require "scripts.constants"

local filter = {
  ghost_type = "constant-combinator",
  ghost_name = constants.ENTITY_NAME
}
for _, surface in pairs(game.surfaces) do
  local entities = surface.find_entities_filtered(filter)
  for _, entity in pairs(entities) do
    local tags = entity.valid and entity.tags
    if tags and type(tags.description) == "string" then
      if entity.combinator_description == "" then entity.combinator_description = tags.description end
      tags.description = nil
      entity.tags = tags
    end
  end
end
