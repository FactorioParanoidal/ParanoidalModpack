--[[
  Business logic for the take task feature.
]]--

function todo.on_take_task_click(player, id)
    todo.log("Assigning task " .. id .. " to player " .. player.name)

    local task = todo.get_task_by_id(id)
    if not task or task.assignee then
        todo.refresh_task_table(player)
        return
    end
    task.assignee, task.updated_by = player.name, player.name

    todo.update_main_task_list_for_everyone()
end