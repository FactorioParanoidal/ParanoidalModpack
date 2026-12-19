-- Only for 1x1 loaders and belts which the engine cannot teleport. Do not clear
-- a source line during preparation: a later line, wire or placement can fail.
local allowed = require('scripts/dollies/constants').whitelist_transporter_mode_types
local M = {}

local function copy_settings(source, destination)
    if source.type == 'loader-1x1' then
        destination.loader_type = source.loader_type
    end
    destination.copy_settings(source)
    if source.type == 'loader-1x1' then
        if source.loader_filter_mode then destination.loader_filter_mode = source.loader_filter_mode end
        for i = 1, source.filter_slot_count do
            destination.set_filter(i, source.get_filter(i))
        end
        local override = source.loader_belt_stack_size_override
        if override and override > 0 then destination.loader_belt_stack_size_override = override end
    end
    destination.health = source.health
    destination.destructible = source.destructible
    destination.minable_flag = source.minable_flag
    destination.operable = source.operable
    destination.rotatable = source.rotatable
end

local function copy_wires(source, destination)
    for _, connector in pairs(source.get_wire_connectors(false) or {}) do
        local outgoing = destination.get_wire_connector(connector.wire_connector_id, true)
        if not outgoing then return false end
        for _, connection in pairs(connector.connections) do
            local other = connection.target
            if other.owner == source then
                other = destination.get_wire_connector(other.wire_connector_id, true)
            end
            if not other then return false end
            local origin = connection.origin
            local check = origin == defines.wire_origin.player and other.owner.surface_index == destination.surface_index
            if not outgoing.is_connected_to(other, origin) and not outgoing.connect_to(other, check, origin) then
                return false
            end
        end
    end
    return true
end

local function copy_contents(source, destination)
    for i = 1, source.get_max_transport_line_index() do
        local from = source.get_transport_line(i)
        local to = destination.get_transport_line(i)
        for _, row in ipairs(from.get_detailed_contents()) do
            -- Preserve full stacks (including their quality and spoilage), not
            -- only the first item that happened to fit at the back of the line.
            if row.position > to.line_length or not to.insert_at(row.position, row.stack, row.stack.count) then
                return false
            end
        end
    end
    return true
end

local function prepare(source, destination)
    copy_settings(source, destination)
    if not copy_wires(source, destination) then return 'picker-dollies.wires-maxed' end
    if not copy_contents(source, destination) then return 'picker-dollies.no-room' end
end

function M.move(source, player, position)
    if not allowed[source.type] or source.item_request_proxy or source.to_be_deconstructed() or source.to_be_upgraded() then
        return nil, 'picker-dollies.cant-be-teleported'
    end
    if not player.can_place_entity {name = source.name, position = position, direction = source.direction} then
        return nil, 'picker-dollies.no-room'
    end
    local destination = source.surface.create_entity {
        name = source.name, direction = source.direction, position = position,
        quality = source.quality, force = source.force, create_build_effect_smoke = false,
    }
    if not destination then return nil, 'picker-dollies.no-room' end

    -- Some modded loaders expose read-only configuration. On any refusal discard
    -- only the provisional entity and its copies; the original is still intact.
    local ok, reason = pcall(prepare, source, destination)
    if ok and not reason and source.destroy() then return destination end
    if destination.valid then destination.destroy() end
    if not ok then
        log('PickerDollies: could not transfer ' .. source.name .. ': ' .. tostring(reason))
        reason = 'picker-dollies.cant-be-teleported'
    end
    return nil, reason or 'picker-dollies.cant-be-teleported'
end

return M
