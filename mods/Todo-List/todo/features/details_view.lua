function todo.should_show_task_details(player, id)
    return storage.todo.settings[player.name] and
            storage.todo.settings[player.name].expanded_tasks and
            storage.todo.settings[player.name].expanded_tasks[id] == true
end

function todo.on_show_task_details_click(player, id)
    -- A second player may already have removed the task.
    if todo.get_task_by_id(id) then todo.set_show_task_details(player, id, true) end

    todo.refresh_task_table(player)
end

function todo.on_hide_task_details_click(player, id)
    todo.set_show_task_details(player, id, nil)

    todo.refresh_task_table(player)
end

-- Called after deletion, never when moving a task between the two lists.
function todo.forget_task_details(removed)
    if not next(removed) then return end
    -- Preserve the preference if a legacy list still contains the same ID.
    for _, list in ipairs({storage.todo.open, storage.todo.done}) do
        for _, task in pairs(list) do
            if removed[task.id] then removed[task.id] = nil end
        end
    end
    local first = next(removed)
    if not first then return end
    local single = not next(removed, first)
    for _, options in pairs(storage.todo.settings or {}) do
        local expanded = options.expanded_tasks
        if expanded then
            if single then
                expanded[first] = nil
            else
                for id in pairs(expanded) do
                    if removed[id] then expanded[id] = nil end
                end
            end
        end
    end
end

function todo.set_show_task_details(player, id, value)
    if not storage.todo.settings[player.name] then
        storage.todo.settings[player.name] = {}
    end

    if not storage.todo.settings[player.name].expanded_tasks then
        storage.todo.settings[player.name].expanded_tasks = {}
    end


    storage.todo.settings[player.name].expanded_tasks[id] = value
end