--[[
  Business logic for the clean feature.
]]--

function todo.on_clean_confirm(player)
    local completed_checkbox, in_progress_checkbox = todo.get_clean_checkboxes(player)

    if completed_checkbox and in_progress_checkbox then
        local removed = {}
        local function clear(list)
            for _, task in pairs(storage.todo[list]) do
                if task.id then removed[task.id] = true end
            end
            storage.todo[list] = {}
        end
        if completed_checkbox.state then clear("done") end
        if in_progress_checkbox.state then clear("open") end
        todo.forget_task_details(removed)
    end

    todo.destroy_clean_confirm_dialog(player)
    todo.destroy_clean_dialog(player)

    todo.update_export_dialog_button_state()

    todo.update_main_task_list_for_everyone()
end
