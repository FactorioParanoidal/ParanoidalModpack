-- Only the output -> input connection bypasses a valve. A pump may expose
-- several ports; finding an unrelated target first is not a negative result.
local connections = {}
local names, supported, pumps = {}, {}, {}
for _, entry in ipairs(require("config")) do
    if prototypes.entity[entry.name] then
        names[#names + 1] = entry.name
        supported[entry.name] = true
    end
end
for name, prototype in pairs(prototypes.get_entity_filtered{{filter = "type", type = "pump"}}) do
    if not prototype.hidden then pumps[name] = true end
end

local function real_name(entity)
    return entity.type == "entity-ghost" and entity.ghost_name or entity.name
end

local function pump(entity)
    local kind = entity.type
    return kind == "pump" or (kind == "entity-ghost" and entity.ghost_type == "pump")
end

local function points_back(back, entity, box, index, incoming)
    return back.target == entity and back.flow_direction == incoming
        and (not back.target_fluidbox_index or back.target_fluidbox_index == box)
        and (not back.target_pipe_connection_index or back.target_pipe_connection_index == index)
end

local function reciprocal(ports, target_index, entity, box, index, incoming)
    if not ports then return false end
    -- With an explicit index, even another port on the same pair cannot match.
    if target_index then
        local back = ports[target_index]
        return back and points_back(back, entity, box, index, incoming)
    end
    for _, back in pairs(ports) do
        if points_back(back, entity, box, index, incoming) then return true end
    end
    return false
end

local no_ports = {}

local function matching_valve(entity, from_valve)
    local outgoing = from_valve and "output" or "input"
    local incoming = from_valve and "input" or "output"
    for box = 1, entity.fluids_count do
        for index, port in pairs(entity.get_fluid_box_pipe_connections(box) or no_ports) do
            local other = port.target
            if port.flow_direction == outgoing and other and other.valid and
                ((from_valve and pump(other)) or (not from_valve and supported[real_name(other)])) then
                local target_box = port.target_fluidbox_index or 1
                if target_box > 0 and target_box <= other.fluids_count then
                    local ports = other.get_fluid_box_pipe_connections(target_box)
                    if reciprocal(ports, port.target_pipe_connection_index, entity, box, index, incoming) then
                        return from_valve and entity or other
                    end
                end
            end
        end
    end
end

local function print_location(receiver, valve)
    receiver.print{"valves.warn-found-at", "[entity=" .. real_name(valve) .. "]", valve.gps_tag}
end

local function warn(event)
    local entity = event.destination or event.entity
    if not (entity and entity.valid) then return end
    local name = real_name(entity)
    if not (supported[name] or pumps[name]) then return end
    local valve = matching_valve(entity, supported[name] == true)
    if not valve then return end
    local player = event.player_index and game.get_player(event.player_index)
    if player then
        player.play_sound{path = "utility/cannot_build"}
        player.create_local_flying_text{
            text = {"valves.flying-warning-bad-connection"}, position = entity.position,
            surface = entity.surface, color = {r = 1, g = 0, b = 0}, speed = 0.7, time_to_live = 120,
        }
    else
        local force = valve.force
        force.play_sound{path = "utility/cannot_build"}
        force.print{"valves.warn-all-found-extended", 1}
        print_location(force, valve)
    end
end

-- A configuration change queries each surface once, then reports in force order.
-- An explicit player command narrows the engine search to that player's force.
local function collect(force)
    local by_force = {}
    if #names == 0 then return by_force end
    local query = {name = names, force = force}
    for _, surface in pairs(game.surfaces) do
        for _, valve in pairs(surface.find_entities_filtered(query)) do
            if matching_valve(valve, true) then
                local id = valve.force_index
                local list = by_force[id] or {}
                list[#list + 1] = valve
                by_force[id] = list
            end
        end
    end
    return by_force
end

local function report(receiver, bad, automatic)
    if not bad then
        if not automatic then receiver.print{"valves.warn-all-found-none"} end
        return
    end
    receiver.print{automatic and "valves.warn-all-found-extended" or "valves.warn-all-found", #bad}
    for _, valve in ipairs(bad) do print_location(receiver, valve) end
    if automatic then receiver.print{"valves.warn-show-again"} end
end

function connections.report_all()
    local bad = collect()
    for _, force in pairs(game.forces) do report(force, bad[force.index], true) end
end

commands.add_command("valves-find-bad-connections", {"valves.warn-command-help"}, function(command)
    if not command.player_index then
        local message = "Проверка клапанов относится к команде игрока. Запустите её в игре."
        localised_print(message)
        rcon.print(message)
        return
    end
    local player = game.get_player(command.player_index)
    if player then report(player, collect(player.force)[player.force.index], false) end
end)

local filters = {}
for _, set in ipairs{supported, pumps} do
    for name in pairs(set) do
        filters[#filters + 1] = {filter = "name", name = name}
        filters[#filters + 1] = {filter = "ghost_name", name = name}
    end
end
local events = defines.events
if #filters > 0 then
    for _, id in ipairs{events.on_built_entity, events.on_robot_built_entity, events.on_space_platform_built_entity,
        events.script_raised_built, events.script_raised_revive, events.on_entity_cloned, events.script_raised_teleported} do
        script.on_event(id, warn, filters)
    end
end
script.on_event({events.on_player_rotated_entity, events.on_player_flipped_entity}, warn)
script.on_event(events.on_blueprint_settings_pasted, function(event)
    if event.previous_direction or event.mirrored then warn(event) end
end)

return connections
