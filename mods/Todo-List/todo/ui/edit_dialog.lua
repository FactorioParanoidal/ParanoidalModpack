function todo.create_edit_task_dialog(player, id)
    local task = todo.get_task_by_id(id)
    if (not task) then
        return
    end

    local old_dialog = todo.get_edit_dialog(player)
    if (old_dialog ~= nil) then
        old_dialog.destroy()
    end
    local dialog = todo.create_frame(player, "todo_edit_dialog", { todo.translate(player, "edit_title") })
    dialog.tags = {task_id = task.id, title = task.title or "", description = task.task or "",
        assignee = task.assignee or false, revision = storage.todo.revision or 0}

    local table = dialog.add({
        type = "table",
        style = "todo_table_default",
        name = "todo_edit_task_table",
        column_count = 2
    })

    -- Task title field
    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_task_title_label",
        -- we are reusing the add translations. As soon as they diverge we will change that.
        caption = { todo.translate(player, "add_task_title") }
    })

    local title_field = table.add({
        type = "textfield",
        style = "todo_textfield_default",
        name = "todo_edit_task_title",
        text = task.title,
        icon_selector = true
    })

    -- Task description field
    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_task_label",
        caption = { todo.translate(player, "add_task") }
    })

    table.add({
        type = "text-box",
        style = "todo_textbox_default",
        name = "todo_edit_task_textbox",
        text = task.task,
        icon_selector = true
    })

    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_assignee_label",
        caption = { todo.translate(player, "add_assignee") }
    })

    local players, lookup, c, names = todo.get_player_list(player)

    local assign_index = 1
    if task.assignee then
        -- An imported or removed assignee may not be in game.players.
        assign_index = lookup[task.assignee] or (#players + 1)
        if not players[assign_index] then
            players[assign_index] = todo.display_player_name(task.assignee)
            names[assign_index] = task.assignee
        end
    elseif todo.is_auto_assign(player) and c == 1 then
        assign_index = lookup[player.name]
    end
    table.add({
        type = "drop-down",
        style = "todo_dropdown_default",
        name = "todo_edit_assignee_drop_down",
        items = players,
        tags = {assignee_names = names},
        selected_index = assign_index
    })

    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_created_by_label",
        caption = { todo.translate(player, "created_by") }
    })
    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_created_by_playername",
        caption = todo.display_player_name(task.created_by)
    })

    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_updated_by_label",
        caption = { todo.translate(player, "updated_by") }
    })

    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_updated_by_playername",
        caption = todo.display_player_name(task.updated_by)
    })

    table.add({
        type = "label",
        style = "todo_label_default",
        name = "todo_edit_delete_label",
        caption = { todo.translate(player, "delete") }
    })

    table.add({
        type = "button",
        style = "todo_button_default",
        name = "todo_edit_delete_button_" .. task.id,
        caption = { todo.translate(player, "delete") }
    })

    local flow = dialog.add({
        type = "flow",
        name = "todo_edit_button_flow",
        direction = "horizontal"
    })

    flow.add({
        type = "button",
        style = "todo_button_default",
        name = "todo_edit_cancel_button",
        caption = { todo.translate(player, "cancel") }
    })

    flow.add({
        type = "button",
        style = "todo_button_default",
        name = "todo_edit_save_changes_button_" .. task.id,
        caption = { todo.translate(player, "update") }
    })

    dialog.force_auto_center()
    title_field.focus()
end

function todo.get_edit_dialog(player)
    local gui = player.gui.screen
    if gui.todo_edit_dialog and gui.todo_edit_dialog.get_mod() == script.mod_name then
        return gui.todo_edit_dialog
    else
        return nil
    end
end
