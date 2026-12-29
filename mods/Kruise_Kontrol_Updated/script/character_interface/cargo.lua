-- Move actual items. A partially used stack is not interchangeable with
-- the same count of newly created items of the same prototype.
local Cargo = {}

local function size(stack)
    return stack.valid_for_read and stack.count or 0
end

function Cargo.move(source, destination, limit)
    if not (destination and destination.valid and source and source.valid_for_read) or limit <= 0 then return 0 end
    local before = source.count
    if before <= limit then
        destination.transfer_from_stack(source)
        return before - size(source)
    end
    -- Keep normal insertion order: merge first, then use vacant slots.
    local name, quality = source.name, source.quality.name
    local remaining = limit
    for pass = 1, 2 do
        for i = 1, #destination do
            local slot = destination[i]
            if (pass == 1 and slot.valid_for_read and slot.name == name and slot.quality.name == quality)
                or (pass == 2 and not slot.valid_for_read) then
                slot.transfer_stack(source, remaining)
                remaining = limit - (before - size(source))
                if remaining <= 0 or not source.valid_for_read then return before - size(source) end
            end
        end
    end
    return before - size(source)
end

-- A fuel job pays into the burner, not the cargo hold of the same vehicle.
function Cargo.fuel(inventory, target, name, wanted)
    local burner = target.get_fuel_inventory()
    if not (inventory and burner and burner.valid and burner.is_empty()) then return 0 end
    local filter = {name = name, quality = "normal"}
    if inventory.get_item_count(filter) < wanted then return 0 end
    local moved = 0
    while moved < wanted do
        local source = inventory.find_item_stack(filter)
        if not source then break end
        local count = Cargo.move(source, burner, wanted - moved)
        if count <= 0 then break end
        moved = moved + count
    end
    return moved
end

local function spill(stack, surface, position, force)
    if not (surface.valid and force.valid and stack.valid_for_read) then return end
    local count, name, quality = stack.count, stack.name, stack.quality.name
    local drops = surface.spill_item_stack{
        position = position, stack = stack, force = force, allow_belts = false, drop_full_stack = true,
    }
    for _, entity in pairs(drops or {}) do
        local dropped = entity.valid and entity.stack
        if dropped and dropped.valid_for_read and dropped.name == name and dropped.quality.name == quality then
            count = count - dropped.count
        end
    end
    if count <= 0 then stack.clear() elseif count < stack.count then stack.count = count end
end

local function retain(held, player, force)
    if not (player and player.valid) then
        local archive = storage.kruise_unclaimed or {}
        storage.kruise_unclaimed = archive
        archive[#archive + 1] = {inventory = held, force = force, tick = game.tick}
        log("Kruise Kontrol: unclaimed placement payment after player removal")
        return
    end
    local pending = storage.kruise_receipts or {}
    storage.kruise_receipts = pending
    local list = pending[player.index] or {}
    pending[player.index] = list
    list[#list + 1] = {inventory = held, player = player, force = force}
    player.print{"kruise-refund-pending"}
end

local returning = {}
function Cargo.retry(event)
    local pending, index = storage.kruise_receipts, event.player_index
    local list = pending and pending[index]
    if not list or returning[index] then return end
    local player = game.get_player(index)
    if not player or player.controller_type ~= defines.controllers.character then return end
    local body = player.character
    if not (body and body.valid and body.player == player and body.force == player.force) then return end
    local inventory = body.get_main_inventory()
    if not inventory then return end
    returning[index] = true
    for i = #list, 1, -1 do
        local receipt = list[i]
        local held = receipt.inventory
        if receipt.player == player and player.force == receipt.force and held.valid then
            for slot = 1, #held do
                if held[slot].valid_for_read then inventory.transfer_from_stack(held[slot]) end
            end
            if held.is_empty() then held.destroy() end
        end
        if not held.valid then table.remove(list, i) end
    end
    returning[index] = nil
    if not list[1] then pending[index] = nil end
    if not next(pending) then storage.kruise_receipts = nil end
end

-- A force merge is a transfer of ownership, not a player switching sides.
-- Remap while source is valid; never infer a successor from a reused name.
function Cargo.merging(event)
    for _, list in pairs(storage.kruise_receipts or {}) do
        for _, receipt in ipairs(list) do
            if receipt.force == event.source then receipt.force = event.destination end
        end
    end
    for _, receipt in ipairs(storage.kruise_unclaimed or {}) do
        if receipt.force == event.source then receipt.force = event.destination end
    end
end

function Cargo.merged(event)
    for index, list in pairs(storage.kruise_receipts or {}) do
        for _, receipt in ipairs(list) do
            if receipt.force == event.destination then
                Cargo.retry{player_index = index}
                break
            end
        end
    end
end

function Cargo.remove_player(index)
    local pending = storage.kruise_receipts
    local list = pending and pending[index]
    if not list then return end
    pending[index] = nil
    if not next(pending) then storage.kruise_receipts = nil end
    for _, receipt in ipairs(list) do
        if receipt.inventory.valid then retain(receipt.inventory, nil, receipt.force) end
    end
end

-- Ghost revival has no source-item parameter. An instance with opaque data
-- can only be used by a single-item fast replacement that receives that stack.
local function usable(stack, job, count)
    if stack.item or stack.item_number then
        return count == 1 and job.type == "upgrade" and stack.is_item_with_entity_data
    end
    return stack.health == 1 or (count == 1 and job.target.valid and job.target.type ~= "tile-ghost")
end

-- Probes while approaching a target only need a verdict. The payment
-- itself must select fresh sources from the current inventory.
local function select_payment(inventory, job, name, quality, count, sources)
    if count < 1 then return false end
    local first = inventory.find_item_stack{name = name, quality = quality}
    if not first then return false end
    if first.count >= count and usable(first, job, count) then
        if sources then sources[1] = first end
        return true
    end
    local total = 0
    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read and stack.name == name and stack.quality.name == quality and usable(stack, job, count) then
            if sources then sources[#sources + 1] = stack end
            total = total + stack.count
            if total >= count then return true end
        end
    end
    return false
end

function Cargo.can_pay(inventory, job, item, quality)
    return select_payment(inventory, job, item.name, quality, item.count)
end

function Cargo.pay(character, item, action)
    local body, job = character.entity, character.state_stack[1]
    if not job or not character:owns_body() then return end
    local inventory = body.get_main_inventory()
    if not inventory then return end
    local sources = {}
    if not select_payment(inventory, job, item.name, item.quality, item.count, sources) then return end
    local surface, position, force, player = body.surface, body.position, body.force, body.player
    local held = game.create_inventory(#sources)
    local remaining = item.count
    for i, stack in ipairs(sources) do
        if not (stack.valid and stack.valid_for_read and stack.name == item.name
            and stack.quality.name == item.quality and usable(stack, job, item.count)) then break end
        held[i].transfer_stack(stack, math.min(stack.count, remaining))
        if not held[i].valid_for_read then break end
        remaining = remaining - held[i].count
        if remaining == 0 then break end
    end
    local result, displaced
    if remaining == 0 and character.state_stack[1] == job and character:owns_body() then
        result, displaced = action(item.count == 1 and held[1] or nil)
    end
    -- Displaced items are never the construction payment. Return each native
    -- stack once, even if a synchronous listener changed the player's body.
    local function give_back(box)
        local can_return = inventory.valid and body.valid and body.force == force and body.player == player
            and body.get_main_inventory() == inventory
        for i = 1, #box do
            local stack = box[i]
            if can_return and stack.valid_for_read then inventory.transfer_from_stack(stack) end
            if stack.valid_for_read then spill(stack, surface, position, force) end
        end
        if box.is_empty() then box.destroy() else retain(box, player, force) end
    end
    if result then held.destroy() else give_back(held) end
    if displaced and displaced.valid then give_back(displaced) end
    return result
end

return Cargo
