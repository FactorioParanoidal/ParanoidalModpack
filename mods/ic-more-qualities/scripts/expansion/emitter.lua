-- Status signals for the circuit network. A hidden constant combinator sits inside the workshop or
-- post and is connected to both of its circuit connectors with script wires, so every network the
-- player connects to the building receives the signals. Created only when network control is on.
local names = require("scripts.expansion.names")
local M = {}

local connectors = {"circuit_red", "circuit_green"}

local function connect(emitter, host)
    for _, id in ipairs(connectors) do
        local wire = defines.wire_connector_id[id]
        local from, to = emitter.get_wire_connector(wire, true), host.get_wire_connector(wire, true)
        if not (from and to) then return false end
        if not from.is_connected_to(to) and not from.connect_to(to, false, defines.wire_origin.script) then
            return false
        end
    end
    return true
end

function M.create(host)
    if not (host and host.valid) then return nil end
    local emitter = host.surface.create_entity({
        name = names.emitter, position = host.position, force = host.force,
        create_build_effect_smoke = false, raise_built = false,
    })
    if not emitter then return nil end
    emitter.destructible = false
    emitter.operable = false
    if connect(emitter, host) then return emitter end
    emitter.destroy()
end

function M.destroy(emitter)
    if emitter and emitter.valid then emitter.destroy() end
end

-- Only keep a helper at the live footprint, wired to this host by create().
function M.reanchor(record)
    local host, part = record.entity, record.emitter
    if part and part.valid and part.surface == host.surface and part.force == host.force
        and part.position.x == host.position.x and part.position.y == host.position.y and connect(part, host) then
        record.emitted = nil
        return
    end
    M.destroy(part)
    record.emitter, record.emitted = M.create(host), nil
end

-- values: array of {signal name, value}. Rewrites the section only when something changed.
function M.set(record, values)
    local emitter = record.emitter
    if not (emitter and emitter.valid) then return end
    local previous = record.emitted
    local changed = type(previous) ~= "table" or #previous ~= #values
    for i, entry in ipairs(values) do
        local value = math.max(-2147483648, math.min(2147483647, math.floor(entry[2] + 0.5)))
        entry[2] = value
        if not changed and previous[i] ~= value then changed = true end
    end
    if not changed then return end
    local behavior = emitter.get_or_create_control_behavior()
    local section = behavior.get_section(1) or behavior.add_section()
    if not section then return end
    local filters, sent = {}, {}
    for i, entry in ipairs(values) do
        local value = entry[2]
        sent[i] = value
        if value ~= 0 then
            filters[#filters + 1] = {value = {type = "virtual", name = entry[1], quality = "normal"}, min = value}
        end
    end
    section.filters = filters
    record.emitted = sent
end

-- Sum of a command signal on both wires of the building.
function M.read(host, name)
    if not (host and host.valid) then return 0 end
    local red, green = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
    local signal = {type = "virtual", name = name}
    if host.get_wire_connector(red, false) then return host.get_signal(signal, red, green) or 0 end
    if host.get_wire_connector(green, false) then return host.get_signal(signal, green) or 0 end
    return 0
end

return M
