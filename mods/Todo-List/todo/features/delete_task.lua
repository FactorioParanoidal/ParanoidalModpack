--[[
  Business logic for the delete task feature.
]]--

function todo.on_edit_confirm_delete_click(player, id)
    local dialog = todo.get_edit_dialog(player)
    if not dialog then return end
    local base = dialog.tags
    if base.task_id ~= id or base.revision ~= (storage.todo.revision or 0) then
        todo.set_transfer_status(dialog, {"todo-action.delete-conflict"})
        return
    end
    todo.delete_task(id)
    dialog.destroy()

    todo.update_export_dialog_button_state()

    todo.update_main_task_list_for_everyone()
end

function todo.delete_task(id)
    for i, task in pairs(storage.todo.open) do
        if (task.id == id) then
            table.remove(storage.todo.open, i)
            todo.forget_task_details({[id] = true})
            return
        end
    end

    for i, task in pairs(storage.todo.done) do
        if (task.id == id) then
            table.remove(storage.todo.done, i)
            todo.forget_task_details({[id] = true})
            return
        end
    end
end

function todo.create_delete_confirmation_button(player, element, id)
    local table = element.parent
    element.destroy()

    table.add({
        type = "button",
        style = "todo_button_default",
        name = "todo_edit_confirm_deletion_button_" .. id,
        caption = { todo.translate(player, "confirm_deletion") }
    })
end
