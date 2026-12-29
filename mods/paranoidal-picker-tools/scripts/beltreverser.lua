-------------------------------------------------------------------------------
-- Belt Reverser, based on Belt Reverser 2.0 (belt-reverser-space-age) by Cornbread, MIT.
-- Follow the engine's connections, not entities found near an assumed tile centre.
-------------------------------------------------------------------------------
local events = require('utils/events')
local interface = require('utils/interface')
local loader = {loader = true, ['loader-1x1'] = true}

local function eligible(entity, force)
    if not (entity and entity.valid and entity.force == force) then return false end
    local kind = entity.type
    return kind == 'transport-belt' or kind == 'underground-belt' or loader[kind]
end

-- A straight feed takes precedence over side loads. A corner has exactly one
-- lateral input; a junction fed from both sides is not part of either branch.
local function previous(belt, force)
    local kind = belt.type
    if kind == 'underground-belt' and belt.belt_to_ground_type == 'output' then
        local partner = belt.underground_belt_neighbour
        if eligible(partner, force) then return partner end
        return
    end
    if loader[kind] and belt.loader_type == 'output' then return end
    local direction, corner, ambiguous = belt.direction
    for _, input in ipairs(belt.belt_neighbours.inputs) do
        if input.direction == direction then
            if eligible(input, force) then return input end
            return
        end
        if corner then ambiguous = true end
        corner = input
    end
    if kind == 'transport-belt' and not ambiguous and eligible(corner, force) then return corner end
end

local function following(belt, force)
    local kind = belt.type
    if kind == 'underground-belt' and belt.belt_to_ground_type == 'input' then
        local partner = belt.underground_belt_neighbour
        if eligible(partner, force) then return partner end
        return
    end
    if loader[kind] and belt.loader_type == 'input' then return end
    for _, output in ipairs(belt.belt_neighbours.outputs) do
        if eligible(output, force) and previous(output, force) == belt then return output end
    end
end

-- Trace in both directions from the selection. Store the chain in rotation
-- order (tail first), so an upstream bend never sees an already rotated input.
local function trace(selected, force)
    local seen = {[selected.unit_number] = true}
    local upstream, downstream = {selected}, {}
    local head, tail = selected, selected
    local loop = false
    while true do
        local input = previous(head, force)
        if not input then break end
        if seen[input.unit_number] then
            loop = input == selected
            break
        end
        seen[input.unit_number], head = true, input
        upstream[#upstream + 1] = input
    end
    if not loop then
        while true do
            local output = following(tail, force)
            if not output or seen[output.unit_number] then break end
            seen[output.unit_number], tail = true, output
            downstream[#downstream + 1] = output
        end
    end
    if not downstream[1] then return upstream, seen, loop end
    local chain = {}
    for i = #downstream, 1, -1 do chain[#chain + 1] = downstream[i] end
    for i = 1, #upstream do chain[#chain + 1] = upstream[i] end
    return chain, seen, loop
end

local function plan(chain, seen, loop)
    local steps = {}
    for i, belt in ipairs(chain) do
        local kind = belt.type
        local partner = kind == 'underground-belt' and belt.underground_belt_neighbour
        -- An underground rotation affects both ends. Never touch an unplanned end.
        if partner and (not partner.rotatable or not seen[partner.unit_number]) then return end
        if not (partner and belt.belt_to_ground_type == 'output') then
            if not belt.rotatable then return end
            local source = chain[i + 1] or (loop and chain[1]) or belt
            local target = (source.direction + 8) % 16
            local direction = belt.direction
            local turn = (target - direction) % 16
            if kind == 'transport-belt' and turn ~= 4 and turn ~= 8 and turn ~= 12 then return end
            steps[#steps + 1] = {belt = belt, position = belt.position, direction = direction, partner = partner,
                target = kind == 'transport-belt' and target, reverse = turn == 12, twice = kind == 'transport-belt' and turn == 8}
        end
    end
    return steps
end

local function reverse(event)
    local player = game.get_player(event.player_index)
    if not (player and player.connected) or player.controller_type == defines.controllers.ghost then return end
    local selected, force = player.selected, player.force
    if not eligible(selected, force) then return end
    local surface_index = selected.surface.index
    local chain, seen, loop = trace(selected, force)
    local steps = plan(chain, seen, loop)
    if not steps or #steps == 0 then return end
    local function owned(step)
        local belt = step.belt
        if not (player.valid and force.valid and player.force == force and belt.valid and belt.force == force
            and belt.surface_index == surface_index) then return false end
        local position = belt.position
        if position.x ~= step.position.x or position.y ~= step.position.y then return false end
        if belt.type ~= 'underground-belt' then return true end
        local partner = step.partner
        return belt.underground_belt_neighbour == (partner or nil) and (not partner or partner.valid and partner.force == force)
    end
    for _, step in ipairs(steps) do
        -- rotate raises synchronous events. Do not follow a replacement or turn a moved belt twice.
        local belt = step.belt
        if not owned(step) or not belt.rotatable or belt.direction ~= step.direction then return end
        if not belt.rotate{by_player = player, reverse = step.reverse} then return end
        if step.twice then
            if not owned(step) or belt.direction ~= (step.direction + 4) % 16 then return end
            if not belt.rotate{by_player = player} then return end
        end
        if not owned(step) or (step.target and belt.direction ~= step.target) then return end
        step.finished = belt.direction
    end
    -- The public event credits the whole segment. A later listener can invalidate an earlier step.
    for _, step in ipairs(steps) do
        if not owned(step) or step.belt.direction ~= step.finished then return end
    end
    if player.valid and force.valid and player.force == force then
        script.raise_event(interface.get_belt_reversed_event(), {
            player_index = player.index, force_index = force.index, surface_index = surface_index, length = #chain,
        })
    end
end

events.on('ReverseEntireBelt', reverse)
