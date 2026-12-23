-- Cancelled handcraft (Paranoidal fix 2026-10-19). A prerequisite the game queued itself is crafted
-- without a defect roll (handcraft.queued_prerequisite): its consumer expects it. Cancelling the
-- consumer returned that item at standard quality, so a defect-capable product could be farmed by
-- queueing its consumer and cancelling it (e.g. stone furnaces from burner drills).
--
-- Simple variant chosen by the user: the player remembers the names of finished products that skipped
-- their roll as prerequisites while the queue is not empty; every standard item of such a name returned
-- by a cancel gets one roll per item, also the player's own ones that went into the cancelled craft.
-- Materials, raw resources, items without defects (no_defect) and non-standard returned items are never
-- touched. Factorio 2.1.24 returns (or spills) the actual event inventory *after* the handler.
-- An ordinary cancel changes that lot, not a same-name stack found after native merging. When
-- one native slot splits into several grades, the extra grades remain in a private inventory
-- until delivered. Queue re-admission must see the original grades and keeps its separate accounting.
local model = require("scripts.defects.model")
local M = {}

-- Synchronous, same-tick transactions only; ordinary cancellations bypass this accounting.
local reorders = {}

function M.begin_queue_reorder(player)
    local body = player and player.valid and player.character
    if not (body and body.valid) then return false end
    local previous = reorders[player.index]
    if previous and previous.tick == game.tick then return false end
    local inventory = player.get_main_inventory()
    if not inventory then return false end
    local before = {}
    local names = storage.ic_cancel and storage.ic_cancel.skipped[player.index] or {}
    for name in pairs(names) do
        before[name] = inventory.get_item_count({name = name, quality = "normal"})
    end
    reorders[player.index] = {tick = game.tick, body = body, before = before, entries = {}}
    return true
end

function M.end_queue_reorder(player)
    if not (player and player.valid) then return false end
    local transaction = reorders[player.index]
    reorders[player.index] = nil
    if not transaction or transaction.tick ~= game.tick or player.character ~= transaction.body then return false end
    local inventory = player.get_main_inventory()
    if not inventory then return false end -- Without a balance there is no confirmed surplus.
    local remaining = {}
    for _, entry in ipairs(transaction.entries) do
        local name = entry.name
        if remaining[name] == nil then
            remaining[name] = math.max(0, inventory.get_item_count({name = name, quality = "normal"})
                - (transaction.before[name] or 0))
        end
        -- The net increase caps the penalty; it does not identify which copies are left.
        entry.count = math.min(entry.count, remaining[name])
        entry.body = transaction.body
        remaining[name] = remaining[name] - entry.count
    end
    return true
end

-- Same item kinds as the handcraft adapter; other kinds keep their returned quality.
local rebuildable = {
    item = true, module = true, capsule = true, gun = true, ammo = true, tool = true,
    ["repair-tool"] = true, armor = true, ["rail-planner"] = true, ["item-with-entity-data"] = true,
}

local function data()
    local root = storage.ic_cancel
    if not root then
        root = {skipped = {}, pending = {}}
        storage.ic_cancel = root
    end
    return root
end

-- Only defect-capable finished products: materials, raw resources and exempt items are never remembered.
function M.can_roll(name, finished, no_defect)
    return finished[name] == true and not (no_defect and no_defect[name])
end

-- A prerequisite skipped its roll (handcraft at control level below 10, standard result).
function M.remember(player_index, name, finished, no_defect)
    if not M.can_roll(name, finished, no_defect) then return end
    local skipped = data().skipped
    local names = skipped[player_index]
    if not names then
        names = {}
        skipped[player_index] = names
    end
    names[name] = true
end

function M.forget(player_index)
    local root = storage.ic_cancel
    if root then root.skipped[player_index] = nil end
end

local function queue_empty(player)
    return not player.character or player.crafting_queue_size == 0
end

-- Forget once the queue has run out: no remembered prerequisite can come back any more.
function M.forget_if_idle(player)
    local root = storage.ic_cancel
    if root and root.skipped[player.index] and queue_empty(player) then root.skipped[player.index] = nil end
end

function M.has_pending()
    local root = storage.ic_cancel
    return root ~= nil and (root.pending[1] ~= nil or (root.recheck and next(root.recheck) ~= nil)
        or (root.delivery_due and root.delivery_due <= game.tick))
end

local function definition(stack, kind, count, quality)
    local result = {name = stack.name, count = count, quality = quality,
        health = stack.health, spoil_percent = stack.spoil_percent}
    if kind == "ammo" then result.ammo = stack.ammo end
    if kind == "tool" or kind == "repair-tool" then
        local prototype = stack.prototype
        local old_quality = stack.quality.name
        if quality == old_quality then
            result.durability = stack.durability
        else
            local old_max, new_max = prototype.get_durability(old_quality), prototype.get_durability(quality)
            if not old_max or not new_max or old_max <= 0 then return nil end
            result.durability = math.min(1, stack.durability / old_max) * new_max
        end
    end
    return result
end

local function plain(stack, name)
    if not (stack.valid_for_read and stack.name == name and stack.quality.name == "normal") then return nil end
    local kind = stack.prototype.type
    if not rebuildable[kind] then return nil end
    local grid = stack.grid
    if grid and next(grid.equipment) then return nil end
    if kind == "item-with-entity-data" and (stack.item_number or stack.entity_label or stack.entity_color) then return nil end
    return kind
end

local function warn(root, key)
    root.warnings = root.warnings or {}
    if root.warnings[key] then return end
    root.warnings[key] = true
    log("IC cancelled handcraft: " .. key)
end

local function matches(stack, name, count, quality)
    return stack.valid_for_read and stack.name == name and stack.count == count and stack.quality.name == quality
end

-- A native refund buffer cannot grow. Commit one grade to the actual return slot only after all
-- the others are real stacks in our inventory; native splitting keeps wear on the correct piece.
local function replace_returned(stack, kind, level, random)
    local grades, groups, defective = {}, 0, 0
    local name, count = stack.name, stack.count
    for _ = 1, count do
        local grade = model.draw(level, random())
        if not grades[grade] then groups = groups + 1 end
        grades[grade] = (grades[grade] or 0) + 1
        if grade < 0 then defective = defective + 1 end
    end
    if defective == 0 then return nil, false end
    local box = game.create_inventory(groups + 1)
    local original = box[1]
    local function refuse()
        box.destroy()
        return nil, true
    end
    if not original.set_stack(stack) or not matches(original, name, count, "normal") then return refuse() end
    local slot = 2
    for grade = 0, -5, -1 do
        local n = grades[grade]
        if n then
            local piece = box[slot]
            if not piece.transfer_stack(original, n) or not matches(piece, name, n, "normal") then return refuse() end
            if grade ~= 0 then
                local quality = model.quality_name(grade)
                local converted = definition(piece, kind, n, quality)
                if not converted or not piece.set_stack(converted) or not matches(piece, name, n, quality) then
                    return refuse()
                end
            end
            slot = slot + 1
        end
    end
    if original.valid_for_read or not stack.swap_stack(box[2]) then return refuse() end
    box[2].clear() -- contains the displaced original, not another refund
    if groups == 1 then box.destroy(); return nil, false end
    return box, false
end

local function keep_delivery(root, box, body, due)
    root.deliveries = root.deliveries or {}
    root.deliveries[#root.deliveries + 1] = {inventory = box, body = body,
        surface = body.surface, position = body.position, due = due}
    root.delivery_due = math.min(root.delivery_due or due, due)
end

function M.on_cancelled(event, finished, no_defect, random)
    local root = storage.ic_cancel
    local names = root and root.skipped[event.player_index]
    local items = event.items
    if not names or not (items and items.valid) then return 0 end
    local transaction = reorders[event.player_index]
    if transaction and transaction.tick ~= event.tick then transaction = nil end
    local player = game.get_player(event.player_index)
    local body = player and player.valid and player.character
    if not transaction and not (body and body.valid) then return 0 end
    local level = not transaction and model.completed_level(player.force.technologies)
    local count = 0
    for i = 1, #items do
        local stack = items[i]
        if stack.valid_for_read and names[stack.name] and stack.quality.name == "normal"
            and M.can_roll(stack.name, finished, no_defect) then
            local name, n = stack.name, stack.count
            count = count + n
            if transaction then
                -- This must not change its quality before the engine re-admits the crafting queue.
                local entry = {player = event.player_index, name = name, count = n, tick = event.tick, reorder = true}
                root.pending[#root.pending + 1] = entry
                transaction.entries[#transaction.entries + 1] = entry
            elseif level < 10 then
                local kind = plain(stack, name)
                if kind then
                    local box, refused = replace_returned(stack, kind, level, random or math.random)
                    if refused then warn(root, "native refund slot refused " .. name .. "; original retained") end
                    if box then keep_delivery(root, box, body, event.tick + 1) end
                end
            end
        end
    end
    if not transaction then
        -- Wait for any other cancellations in this tick before forgetting the queue's prerequisites.
        root.recheck = root.recheck or {}
        root.recheck[event.player_index] = event.tick
    end
    return count
end

local function deliver_split(row)
    local box = row.inventory
    local body = row.body
    local bag = body.valid and body.get_inventory(defines.inventory.character_main)
    local surface, position = row.surface, row.position
    if body.valid then surface, position = body.surface, body.position end
    local empty = true
    for i = 3, #box do
        local piece = box[i]
        if piece.valid_for_read and bag then
            local name, quality = piece.name, piece.quality.name
            for j = 1, #bag do
                local slot = bag[j]
                if not slot.valid_for_read or (slot.name == name and slot.quality.name == quality) then
                    slot.transfer_stack(piece) -- the source itself records partial acceptance and retains wear
                    if not piece.valid_for_read then break end
                end
            end
        end
        if piece.valid_for_read and surface.valid then
            -- At most one newly created stack to account for. A refused creation leaves the owned
            -- piece intact; never remove a matching item from the player's stock to compensate.
            local spec = definition(piece, piece.prototype.type, piece.count, piece.quality.name)
            local drop = spec and surface.create_entity{name = "item-on-ground", position = position, stack = spec}
            if drop then
                local landed = drop.stack
                if matches(landed, spec.name, spec.count, spec.quality) and landed.health == spec.health
                    and (not spec.durability or math.abs(landed.durability - spec.durability) < 1e-6)
                    and (not spec.ammo or landed.ammo == spec.ammo) then
                    drop.to_be_looted = true
                    piece.clear()
                elseif not drop.destroy() then
                    row.quarantined = true -- unconfirmed receipt: never send this piece twice
                    return false
                end
            end
        end
        if piece.valid_for_read then empty = false end
    end
    return empty
end

-- A confirmed net surplus may be indistinguishable from the player's matching stock.
local function convert(root, body, inventory, name, count, quality, tick)
    local changed = 0
    for index = 1, #inventory do
        if changed >= count then break end
        local stack = inventory[index]
        local kind = plain(stack, name)
        if kind then
            local take = math.min(count - changed, stack.count)
            local result = definition(stack, kind, take, quality)
            if not result then break end
            if take == stack.count then
                if stack.set_stack(result) then changed = changed + take end
            else
                local box = game.create_inventory(3)
                -- Split a private copy first. A count decrement alone can leave
                -- wear in the original as well as in the outgoing lot.
                local rest, part, converted = box[1], box[2], box[3]
                local remaining = stack.count - take
                if rest.set_stack(stack) and part.transfer_stack(rest, take)
                    and matches(rest, name, remaining, "normal") and matches(part, name, take, "normal") then
                    result = definition(part, kind, take, quality)
                    if result and converted.set_stack(result) and matches(converted, name, take, quality)
                        and stack.swap_stack(rest) then
                        rest.clear()
                        part.clear()
                        keep_delivery(root, box, body, tick)
                        changed = changed + take
                        box = nil
                    end
                end
                if box then box.destroy() end
            end
        end
    end
    return changed
end

local function deliver_due(root, tick)
    if root.delivery_due and tick >= root.delivery_due then
        local wait, due = {}, nil
        for _, row in ipairs(root.deliveries) do
            if not row.quarantined and tick >= row.due and deliver_split(row) then
                row.inventory.destroy()
            else
                if not row.quarantined then
                    if tick >= row.due then
                        warn(root, "split refund not fully delivered; remaining items held")
                        row.due = tick + 60
                    end
                    due = math.min(due or row.due, row.due)
                else
                    warn(root, "split refund receipt unconfirmed; stopped repeated delivery")
                end
                wait[#wait + 1] = row
            end
        end
        root.deliveries, root.delivery_due = wait[1] and wait or nil, due
    end
end

-- Turning off future rolls does not cancel ownership of a split refund.
function M.deliver_pending(tick)
    local root = storage.ic_cancel
    if root and root.delivery_due and tick >= root.delivery_due then deliver_due(root, tick) end
end

function M.process(tick, get_player, random, finished, no_defect)
    local root = storage.ic_cancel
    if not root then return 0 end
    if root.recheck then
        for index, seen in pairs(root.recheck) do
            if tick > seen then
                root.recheck[index] = nil
                local player = get_player(index)
                if player and player.valid then M.forget_if_idle(player) end
            end
        end
    end
    local later, made = {}, 0
    for _, entry in ipairs(root.pending) do
        if entry.tick >= tick then
            later[#later + 1] = entry
        else
            local player = get_player(entry.player)
            local body = player and player.valid and player.character
            local inventory = entry.body and entry.body.valid and entry.body == body and player.get_main_inventory()
            if entry.count > 0 and (not entry.reorder or not inventory) then
                warn(root, "refund surplus not confirmed for this character; existing inventory unchanged")
            elseif entry.count > 0 and inventory and M.can_roll(entry.name, finished, no_defect) then
                local level = model.completed_level(player.force.technologies)
                if level < 10 then
                    local grades = {}
                    for _ = 1, entry.count do
                        local grade = model.draw(level, random())
                        if grade < 0 then grades[grade] = (grades[grade] or 0) + 1 end
                    end
                    for grade = -5, -1 do
                        if grades[grade] then
                            made = made + convert(root, body, inventory, entry.name, grades[grade], model.quality_name(grade), tick)
                        end
                    end
                end
            end
            if player and player.valid then M.forget_if_idle(player) end
        end
    end
    root.pending = later
    deliver_due(root, tick)
    return made
end

function M.remove_player(player_index)
    reorders[player_index] = nil
    local root = storage.ic_cancel
    if not root then return end
    root.skipped[player_index] = nil
    if root.recheck then root.recheck[player_index] = nil end
    local kept = {}
    for _, entry in ipairs(root.pending) do
        if entry.player ~= player_index then kept[#kept + 1] = entry end
    end
    root.pending = kept
end

return M
