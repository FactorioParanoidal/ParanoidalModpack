local indicators = require("fli/fli")
local blueprint = {}
local tag = "fluid-level-indicator-mode"

function blueprint.mode(tags)
  local mode = tags and tags[tag]
  if indicators.valid_mode(mode) then return mode end
end

local function active_blueprint(event, player)
  -- Only use the record being reassigned, never a different book page in the cursor.
  local record = event.record
  if record then
    if record.valid and record.type == "blueprint" and record.is_blueprint_setup() then return record end
    return
  end
  local setup = player.blueprint_to_setup
  if setup and setup.valid_for_read and setup.is_blueprint and setup.is_blueprint_setup() then return setup end
  local stack = event.stack
  if stack and stack.valid and stack.valid_for_read and stack.is_blueprint and stack.is_blueprint_setup() then return stack end
end

function blueprint.capture(event)
  indicators.ensure()
  if storage.fli_count == 0 then return end
  local player = game.get_player(event.player_index)
  local item = player and active_blueprint(event, player)
  if not item then return end
  local entities
  for index, source in pairs(event.mapping.get()) do
    if indicators.supports(source) and source.force == player.force then
      local mode = storage.flitype[source.unit_number]
      if indicators.valid_mode(mode) then
        -- Mapping may already be obsolete if another handler rewrote the plan.
        -- Refuse mismatched indices; never rewrite the whole blueprint or its tag tables.
        entities = entities or item.get_blueprint_entities() or {}
        local slot = entities[index]
        if slot and slot.entity_number == index and slot.name == source.name then
          item.set_blueprint_entity_tag(index, tag, mode)
        end
      end
    end
  end
end

function blueprint.paste(event)
  local mode = blueprint.mode(event.tags)
  if mode and indicators.supports(event.entity) then indicators.place(event.entity, mode) end
end

function blueprint.copy(event)
  local from, to = event.source, event.destination
  if not (indicators.supports(from) and indicators.supports(to) and from.force == to.force) then return end
  local player = game.get_player(event.player_index)
  if not (player and player.force == to.force) then return end
  indicators.ensure()
  indicators.place(to, storage.flitype[from.unit_number])
end

return blueprint
