-- The arrows describe positions in the visible open list. Leave filtered-out
-- tasks in their exact slots, even for first/last; never manufacture a slot 0.
function todo.move_visible(player, id, step, to_end)
    local frame = todo.get_main_frame(player)
    if not frame then return end
    local search = frame.todo_search_flow and frame.todo_search_flow.todo_search_field
    local term = todo.fold_search(search and search.text or "")
    local tasks = storage.todo.open
    local start
    for i, task in ipairs(tasks) do
        if task.id == id then start = i; break end
    end
    if not start or not todo.task_matches_search(tasks[start], term) then return end
    local current = start
    for i = start + step, step > 0 and #tasks or 1, step do
        if todo.task_matches_search(tasks[i], term) then
            tasks[current], tasks[i] = tasks[i], tasks[current]
            current = i
            if not to_end then break end
        end
    end
    if current ~= start then todo.update_main_task_list_for_everyone() end
end
