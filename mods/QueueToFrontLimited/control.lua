-- Both crafting calls raise events synchronously. Guard only this player and
-- this call; a second player's queue is independent and nothing survives load.
local active = {}
local events = defines.events

local function same_body(state)
    return state.body.valid and state.player.valid and state.player.character == state.body
end

local function notify(state, message)
    if state.player.valid then state.player.print(message) end
end

local function start(state, job, wanted)
    if wanted <= 0 or not same_body(state) then return 0 end
    return state.player.begin_crafting{count=wanted, recipe=job.recipe, silent=true}
end

script.on_event(events.on_player_cancelled_crafting, function(event)
    local state = active[event.player_index]
    local pending = state and state.cancelling
    if pending and event.recipe.valid and event.recipe.name == pending.recipe then
        pending.observed = (pending.observed or 0) + event.cancel_count
    end
end)

local function cancel_tail(state, queue, count, limit_only)
    local tail = queue[#queue]
    local receipt = {recipe=tail.recipe}
    state.cancelling = receipt
    state.player.cancel_crafting{index=tail.index, count=count}
    state.cancelling = nil
    if not same_body(state) then return nil, 0, true end
    -- A limit rejection never replays the queue. A matching cancellation
    -- event already gives the count; only the fallback needs a snapshot.
    if limit_only and receipt.observed then return nil, math.min(count, receipt.observed) end
    local current = state.player.crafting_queue or {}
    local remaining = current[#queue]
    local removed
    if #current < #queue then
        removed = tail.count
    elseif remaining and remaining.index == tail.index and remaining.recipe == tail.recipe
        and remaining.prerequisite == tail.prerequisite then
        removed = math.max(0, tail.count - remaining.count)
    else
        removed = 0
    end
    -- If another listener appended or replaced a job, the event is better
    -- evidence than the old slot. Never re-admit more than we requested.
    local actual = math.min(count, receipt.observed or removed)
    if limit_only then return nil, actual end
    local interrupted = actual ~= count or removed ~= actual or #current >= #queue
    if not interrupted then
        -- Automatic cancellation may also remove prerequisites, not other
        -- direct orders. A changed direct prefix belongs to the other writer.
        local j = #current
        for i = #queue - 1, 1, -1 do
            local old = queue[i]
            if not old.prerequisite then
                while j > 0 and current[j].prerequisite do j = j - 1 end
                if j == 0 or current[j].recipe ~= old.recipe or current[j].count ~= old.count then
                    interrupted = true
                    break
                end
                j = j - 1
            end
        end
        while j > 0 and current[j].prerequisite do j = j - 1 end
        if j > 0 then interrupted = true end
    end
    return current, actual, interrupted
end

local function reorder(state, queue, newest)
    local first, last = queue[1], queue[#queue]
    local progress = first.recipe == last.recipe and state.player.crafting_queue_progress or 0
    local removed, interrupted = {}, false
    while #queue > 0 do
        local tail = queue[#queue]
        local count
        queue, count, interrupted = cancel_tail(state, queue, tail.count)
        if not queue then notify(state, {"qtf-message.body-changed"}); return end
        -- The engine regenerates prerequisites for their consumers.
        if count > 0 and not tail.prerequisite then
            removed[#removed + 1] = {recipe=tail.recipe, count=count}
        end
        if interrupted then break end
    end
    if not interrupted and removed[1] then
        -- A native queue entry can merge an earlier order of the same recipe.
        -- Only this event's count is entitled to jump ahead of older orders.
        local front = removed[1]
        local requested = math.min(newest, front.count)
        local admitted = start(state, front, requested)
        -- The part that could not jump the queue still belongs to the
        -- original tail. Earlier orders may supply its prerequisites.
        front.count = front.count - admitted
        if admitted > 0 and progress > 0 and same_body(state) then
            local current = state.player.crafting_queue
            local head = current and current[1]
            if head and head.recipe == first.recipe and head.prerequisite == first.prerequisite then
                state.player.crafting_queue_progress = math.min(1, progress)
            end
        end
    elseif interrupted then
        notify(state, {"qtf-message.queue-changed"})
    end
    -- On interruption leave the live prefix alone and restore the known suffix.
    for i = #removed, 1, -1 do
        if not same_body(state) then notify(state, {"qtf-message.body-changed"}); return end
        local job = removed[i]
        local count = start(state, job, job.count)
        if count < job.count then
            notify(state, {"qtf-message.queue-restart-short", job.recipe, tostring(count), tostring(job.count)})
        end
    end
end

local function on_pre_player_crafted_item(event)
    local index = event.player_index
    if active[index] or not (storage.queue_to_front and storage.queue_to_front[index]) then return end
    local player = game.get_player(index)
    if not (player and player.valid and player.character and event.recipe.valid and event.queued_count > 0) then return end
    local queue = player.crafting_queue
    if not queue or #queue < 2 then return end
    -- Minime replays already ordered jobs in their original order. Applying
    -- the front shortcut again would reverse them or enforce the limit twice.
    local selector = remote.interfaces.minime
    if selector and selector.is_replaying_craft
        and remote.call("minime", "is_replaying_craft", index, event.recipe.name) then return end
    local tail = queue[#queue]
    if tail.prerequisite or tail.recipe ~= event.recipe.name or tail.count < event.queued_count then
        player.print({"qtf-message.queue-changed"})
        return
    end
    local state = {player=player, body=player.character}
    active[index] = state
    local transaction, old_bonus, extra
    local ok, err = pcall(function()
        if #queue > settings.global["qtfl_queue_limit"].value then
            -- Ordinary cancellation: IC must see the real refund, not a reorder.
            local _, actual = cancel_tail(state, queue, event.queued_count, true)
            notify(state, {actual == event.queued_count and "qtf-message.queue-too-large" or "qtf-message.queue-changed"})
            return
        end
        local interface = remote.interfaces["ic-more-qualities"]
        if interface and interface.begin_queue_reorder and interface.end_queue_reorder then
            transaction = remote.call("ic-more-qualities", "begin_queue_reorder", index)
            if not transaction then notify(state, {"qtf-message.reorder-refused"}); return end
        elseif script.active_mods["ic-more-qualities"] then
            notify(state, {"qtf-message.reorder-refused"})
            return
        end
        if not same_body(state) then return end
        -- Temporary refund space is additive, not a multiple of bonuses owned
        -- by other mods. Restore on the original character even after a swap.
        old_bonus = state.body.character_inventory_slots_bonus
        extra = math.min(5000, 4294967295 - old_bonus)
        state.body.character_inventory_slots_bonus = old_bonus + extra
        reorder(state, queue, event.queued_count)
    end)
    local ended, result = true, true
    if transaction then ended, result = pcall(remote.call, "ic-more-qualities", "end_queue_reorder", index) end
    local restored, restore_err = pcall(function()
        if extra and state.body.valid then
            local live = state.body.character_inventory_slots_bonus
            if live >= old_bonus + extra then state.body.character_inventory_slots_bonus = live - extra
            elseif live ~= old_bonus then notify(state, {"qtf-message.bonus-changed"}) end
        end
    end)
    active[index] = nil
    if not ok then error(err, 0) end
    if not ended then error(result, 0) end
    if not restored then error(restore_err, 0) end
    if not result then notify(state, {"qtf-message.reorder-unsettled"}) end
end

local function queue_to_front(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local preferences = storage.queue_to_front or {}
    storage.queue_to_front = preferences
    preferences[player.index] = not preferences[player.index] or nil
    player.print({preferences[player.index] and "qtf-message.queue-to-front" or "qtf-message.queue-to-back"})
end

local function crafting_queue_list(event)
    local caller = event.player_index and game.get_player(event.player_index)
    for _, player in pairs(game.connected_players) do
        local front = storage.queue_to_front and storage.queue_to_front[player.index]
        local name = player.name ~= "" and player.name or ("#" .. player.index)
        local message = {front and "qtf-message.list-front" or "qtf-message.list-back", name,
            player.character and player.crafting_queue_size or 0}
        if caller then caller.print(message) else log(message) end
    end
end

script.on_init(function() storage.queue_to_front = {} end)
script.on_event({events.on_player_removed, events.on_player_created}, function(event)
    if storage.queue_to_front then storage.queue_to_front[event.player_index] = nil end
end)
script.on_event("queue-to-front", queue_to_front)
script.on_event(events.on_pre_player_crafted_item, on_pre_player_crafted_item)
commands.add_command("crafting_queue_list", {"qtf-message.list-help"}, crafting_queue_list)
