--[[
  Business logic for the clean feature.
]]--

function todo.on_clean_confirm(player)
    local completed_checkbox, in_progress_checkbox = todo.get_clean_checkboxes(player)

    local prompt = todo.get_clean_confirm_dialog(player)
    if not (prompt and completed_checkbox and in_progress_checkbox) then return end
    local snapshot = prompt.tags
    if snapshot.revision ~= (storage.todo.revision or 0) or snapshot.done ~= completed_checkbox.state
        or snapshot.open ~= in_progress_checkbox.state then
        todo.destroy_clean_confirm_dialog(player)
        local options = todo.get_clean_dialog(player)
        if options then todo.set_transfer_status(options, {"todo-action.clean-conflict"}) end
        return
    end
    if snapshot.done or snapshot.open then
        local removed = {}
        local function clear(list)
            for _, task in pairs(storage.todo[list]) do
                if task.id then removed[task.id] = true end
            end
            storage.todo[list] = {}
        end
        if snapshot.done then clear("done") end
        if snapshot.open then clear("open") end
        todo.forget_task_details(removed)
    end

    todo.destroy_clean_confirm_dialog(player)
    todo.destroy_clean_dialog(player)

    todo.update_export_dialog_button_state()

    todo.update_main_task_list_for_everyone()
end
