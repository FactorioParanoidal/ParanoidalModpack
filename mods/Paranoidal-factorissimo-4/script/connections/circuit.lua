local Circuit = {}

Circuit.color = {r = 255 / 255, g = 61 / 255, b = 61 / 255}
Circuit.entity_types = {"factory-circuit-connector"}
Circuit.unlocked = function(force) return force.technologies["factory-connection-type-circuit"].researched end

local circuit_wires = {defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green}
local script_wire = defines.wire_origin.script

local function ensure_wires(a, b)
    for _, color in ipairs(circuit_wires) do
        local x, y = a.get_wire_connector(color, true), b.get_wire_connector(color, true)
        if not (x and y) then return false end
        if not x.is_connected_to(y, script_wire) then
            x.connect_to(y, false, script_wire)
            if not x.is_connected_to(y, script_wire) then return false end
        end
    end
    return true
end

local function relay(pole)
    local entity = pole.surface.create_entity {
        name = "factory-circuit-connector-invisible", position = pole.position, force = pole.force,
    }
    if not entity then return end
    entity.destructible = false
    entity.operable = false
    return entity
end

Circuit.recheck = function(conn)
    local inside, outside = conn.inside_entity, conn.outside_entity
    if not (inside and inside.valid and outside and outside.valid) then return false end
    local a, b = conn.inside_middleman, conn.outside_middleman
    if not (a and a.valid) then a = relay(inside); conn.inside_middleman = a end
    if not (b and b.valid) then b = relay(outside); conn.outside_middleman = b end
    -- Equal network IDs do not prove this bridge exists (two unconnected poles both have ID 0).
    return a and b and ensure_wires(inside, a) and ensure_wires(outside, b) and ensure_wires(a, b), true
end

Circuit.connect = function(factory, cid, cpos, outside_entity, inside_entity)
    if outside_entity.name ~= "factory-circuit-connector" or inside_entity.name ~= "factory-circuit-connector" then return end
    local conn = {inside_entity = inside_entity, outside_entity = outside_entity, do_tick_update = false}
    if Circuit.recheck(conn) then return conn end
    Circuit.destroy(conn)
end

Circuit.indicator_settings = {"b0"}

Circuit.direction = function(conn)
    return "b0", defines.direction.north
end

Circuit.rotate = factorissimo.connection_direction_not_adjustable

Circuit.adjust = factorissimo.connection_rate_not_adjustable

Circuit.destroy = function(conn)
    if conn.inside_middleman and conn.inside_middleman.valid then conn.inside_middleman.destroy() end
    if conn.outside_middleman and conn.outside_middleman.valid then conn.outside_middleman.destroy() end
end

return Circuit
