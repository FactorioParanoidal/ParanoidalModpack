-- Only the construction order and the plasma targets cross the blueprint
-- boundary. Work, fuel requests, machine recipes and live state do not.
local sites = require('sites')
local records = require('site-copies')
local project = sites.helion
local M = {}

function M.settings(tags)
    local value = tags and tags[project.final]
    if type(value) == 'table' then return value end -- Nuclear validates all 18 targets on attach
end

function M.blueprint(event)
    local target, stack = event.record, event.stack
    if not (target and target.valid) and stack and stack.valid and stack.valid_for_read and stack.is_blueprint then target = stack end
    if not (target and target.valid and target.is_blueprint_setup()) then return end
    local entities, by_index, changed
    for index, source in pairs(event.mapping.get()) do
        if source.valid then
            local ghost = source.type == 'entity-ghost'
            local name = ghost and source.ghost_name or source.name
            if name == project.final or sites.lookup(name) == project then
                if not entities then
                    entities, by_index = target.get_blueprint_entities() or {}, {}
                    for i, def in ipairs(entities) do by_index[def.entity_number] = i end
                end
                local i = by_index[index]
                local def = entities[i]
                if def and def.name == name and source.quality.name == (def.quality or 'normal') then
                    local row = not ghost and records.record(source)
                    local settings = row and row.helion_settings or ghost and M.settings(source.tags)
                    local tags = def.tags or {}
                    if settings then tags[project.final] = settings end
                    -- Nuclear runs next and writes the actual host's current targets.
                    entities[i] = {entity_number = index, name = project.machines[1], position = def.position,
                        quality = def.quality, wires = def.wires, tags = tags}
                    changed = true
                end
            end
        end
    end
    if changed then target.set_blueprint_entities(entities, false) end
end

-- Connect the successor before retiring the old site. On failure destroying
-- the tentative successor removes only its own links, including ghost wires.
function M.link(old, new)
    for id, port in pairs(old.get_wire_connectors(false)) do
        for _, connection in pairs(port.connections) do
            local dest = new.get_wire_connector(id, true)
            if not dest or not dest.connect_to(connection.target, false, connection.origin) then return false end
        end
    end
    return true
end

-- script_raised_built has no tags in Factorio 2.1. A blueprint completion
-- is a delayed revival. Suppress only our own exact nested notification.
local reviving = {}
function M.publishing(entity) return reviving[entity.unit_number] end
function M.revive(entity, settings)
    local unit = entity.unit_number
    reviving[unit] = true
    script.raise_script_revive{entity = entity, tags = {[project.final] = settings}}
    reviving[unit] = nil
end

return M
