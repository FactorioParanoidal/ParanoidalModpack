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

-- The publisher overwrites every slot of its numeric scratch array before
-- each call. Only a separate, committed snapshot can enter storage.
function M.set(record, signals, values)
    local emitter = record.emitter
    if not (emitter and emitter.valid) then return end
    local previous = record.emitted
    local changed = type(previous) ~= "table" or #previous ~= #values
    for i = 1, #signals do
        local value = math.max(-2147483648, math.min(2147483647, math.floor(values[i] + 0.5)))
        values[i] = value
        if not changed and previous[i] ~= value then changed = true end
    end
    if not changed then return end
    local behavior = emitter.get_or_create_control_behavior()
    local section = behavior.get_section(1) or behavior.add_section()
    if not section then return end
    local filters, sent = {}, {}
    for i = 1, #signals do
        local value = values[i]
        sent[i] = value
        if value ~= 0 then
            filters[#filters + 1] = {value = signals[i], min = value}
        end
    end
    section.filters = filters
    record.emitted = sent
end

-- Immutable signal definitions are parsed by the engine on assignment.
function M.layout(...)
    local signals = {}
    for i = 1, select('#', ...) do
        signals[i] = {type = "virtual", name = select(i, ...), quality = "normal"}
    end
    return signals
end

local red, green = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
local start = {type = "virtual", name = names.signals.cmd_start}
local pause = {type = "virtual", name = names.signals.cmd_pause}
local stop = {type = "virtual", name = names.signals.cmd_stop}

-- A single live connector check per visit. Never cache the wiring between ticks.
function M.commands(host, with_start)
    if not (host and host.valid) then return false, false, false end
    local wire, extra = red, green
    if not host.get_wire_connector(red, false) then
        if not host.get_wire_connector(green, false) then return false, false, false end
        wire, extra = green, nil
    end
    local get = host.get_signal
    local run = with_start and (get(start, wire, extra) or 0) > 0 or false
    return (get(pause, wire, extra) or 0) > 0, (get(stop, wire, extra) or 0) > 0, run
end

return M
