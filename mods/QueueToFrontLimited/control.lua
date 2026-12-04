local function start(player, job)
    local count = player.begin_crafting{count = job.count, recipe = job.recipe, silent = true}
    if count < job.count then
        player.print({"qtf-message.queue-restart-short", job.recipe, count, job.count})
    end
    return count
end

local function reorder(player, queue)
    local first, last = queue[1], queue[#queue]
    local head_recipe, head_prerequisite = first.recipe, first.prerequisite
    local progress = head_recipe == last.recipe and player.crafting_queue_progress or 0
    local removed, interrupted = {}, false
    while queue and #queue > 0 do
        local length = #queue
        local tail = queue[length]
        local index, recipe, count, prerequisite = tail.index, tail.recipe, tail.count, tail.prerequisite
        -- Both fields are uint32 in the current API. No artificial bound after a debit.
        player.cancel_crafting{index = index, count = count}
        queue = player.crafting_queue
        local cancelled = count
        if queue and #queue >= length then
            local remaining = queue[length]
            cancelled = remaining.index == index and remaining.recipe == recipe and remaining.prerequisite == prerequisite
                and math.max(0, count - remaining.count) or 0
            interrupted = true
        end
        -- A consumer's prerequisites are admitted by the engine again, not requested twice.
        if cancelled > 0 and not prerequisite then
            removed[#removed + 1] = {recipe = recipe, count = cancelled}
        end
        if interrupted then break end
    end

    local from = 1
    if not interrupted and removed[1] then
        from = 2
        local actual = start(player, removed[1])
        local live = player.crafting_queue and player.crafting_queue[1]
        if actual > 0 and progress > 0 and live and live.recipe == head_recipe and live.prerequisite == head_prerequisite then
            player.crafting_queue_progress = progress
        end
    end
    -- An interrupted cancellation leaves the live head alone; re-admit the removed suffix
    -- in its original order, including any verified partial cancellation.
    for i = #removed, from, -1 do start(player, removed[i]) end
end

local function on_pre_player_crafted_item(e)
    if storage.busy_queueing or not (storage.queue_to_front and storage.queue_to_front[e.player_index]) then return end
    local player = game.get_player(e.player_index)
    if not (player and player.valid and player.character) then return end
    local queue = player.crafting_queue
    if not queue or #queue < 2 or queue[#queue].prerequisite then return end

    local old_size = player.character_inventory_slots_bonus
    local quality_transaction
    storage.busy_queueing = true
    local ok, err = pcall(function()
        player.character_inventory_slots_bonus = 10 * old_size + 5000
        if #queue > settings.global["qtfl_queue_limit"].value then
            -- No job is re-admitted on this path. Let IC handle the actual native refund.
            local last = queue[#queue]
            player.print({"qtf-message.queue-too-large"}, {r = 0.8, g = 0.1, b = 0.1})
            player.cancel_crafting{index = last.index, count = last.count}
            return
        end
        local interface = remote.interfaces["ic-more-qualities"]
        if interface and interface.begin_queue_reorder and interface.end_queue_reorder then
            quality_transaction = remote.call("ic-more-qualities", "begin_queue_reorder", player.index)
            if not quality_transaction then return end
        end
        reorder(player, queue)
    end)
    local ended, end_err = true, nil
    if quality_transaction then
        ended, end_err = pcall(remote.call, "ic-more-qualities", "end_queue_reorder", player.index)
    end
    local restored, restore_err = pcall(function() player.character_inventory_slots_bonus = old_size end)
    storage.busy_queueing = false
    if not ok then error(err, 0) end
    if not ended then error(end_err, 0) end
    if not restored then error(restore_err, 0) end
end

local function queue_to_front(e)
    local plr = game.players[e.player_index]
    if not storage.queue_to_front then
        storage.queue_to_front = {}
    end
    if not storage.queue_to_front[e.player_index] then
        storage.queue_to_front[e.player_index] = true
        plr.print({ 'qtf-message.queue-to-front' })
    else
        storage.queue_to_front[e.player_index] = not storage.queue_to_front[e.player_index]
        plr.print({ 'qtf-message.queue-to-back' })
    end
end

local function crafting_queue_list(e)
    for _, player in pairs(game.connected_players) do
        local count = 0
        local mode = "в конец очереди"
        local color = "[color=0.0,1.0,0.1]"

        if player.crafting_queue then
            count = #player.crafting_queue
        end
        if storage.queue_to_front[player.index] then
            mode = "в начало очереди"
            color = "[color=1.0,0.1,0.1]"
        end

        local name = player.name
        local prefix = name ~= "" and name .. ": заказов" or "Заказов"
        game.print(prefix .. " в очереди — " .. count .. "; новые заказы — " .. color .. mode .. "[/color]", player.chat_color)
    end
end

local function on_init()
    storage.queue_to_front = {}
end

script.on_init(on_init)
script.on_event({defines.events.on_player_removed, defines.events.on_player_created}, function(event)
    if storage.queue_to_front then storage.queue_to_front[event.player_index] = nil end
end)
script.on_event('queue-to-front', queue_to_front)
script.on_event(defines.events.on_pre_player_crafted_item, on_pre_player_crafted_item)

commands.add_command("crafting_queue_list", nil, crafting_queue_list)
