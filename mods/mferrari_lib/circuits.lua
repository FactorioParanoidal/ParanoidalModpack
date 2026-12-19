local ids = defines.wire_connector_id
local function connect(entity, target, connector_id)
    if not (entity and entity.valid and target and target.valid) or entity == target then return false end
    local source = entity.get_wire_connector(connector_id, true)
    if not source then return false end
    local sink = target.get_wire_connector(connector_id, true)
    return sink ~= nil and source.connect_to(sink, false)
end

function mf_connect_neighbours(entity, target)
    return connect(entity, target, ids.circuit_red), connect(entity, target, ids.circuit_green)
end

function mf_connect_power_poles(entity, target)
    return connect(entity, target, ids.pole_copper)
end

function get_circuit_connected_entities(entity)
    local result = {[ids.circuit_red] = {}, [ids.circuit_green] = {}}
    if not (entity and entity.valid) then return result end
    -- Keep combinator inputs and outputs distinct. Pole/switch copper is not
    -- a circuit connection and must not be inserted into a missing bucket.
    for id, connector in pairs(entity.get_wire_connectors(false)) do
        if connector.wire_type ~= defines.wire_type.copper then
            local list = result[id] or {}
            result[id] = list
            for _, connection in pairs(connector.connections) do
                local target = connection.target
                local owner = target.valid and target.owner
                if owner and owner.valid then list[#list + 1] = owner end
            end
        end
    end
    return result
end
