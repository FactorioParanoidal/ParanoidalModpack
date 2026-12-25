local schema = require("milestones.schema")
local completion = require("milestones.completion")

local function reply(command, message)
    local player = command.player_index and game.get_player(command.player_index)
    if player then player.print(message) else log(message) end
end

local function permitted(command)
    local player = command.player_index and game.get_player(command.player_index)
    if player and not player.admin then
        reply(command, {"milestones.message_settings_permission_denied"})
        return false
    end
    return true
end

local function player_force(command)
    if not permitted(command) then return nil end
    local player = command.player_index and game.get_player(command.player_index)
    if not player then
        reply(command, {"milestones.message_command_requires_player"})
        return nil
    end
    return get_display_storage_force(player.force)
end

commands.add_command("milestones-debug-print-forces",
    "- Вывести внутреннее состояние сил (только для администраторов).", function(command)
        if not permitted(command) then return end
        local text = serpent.block(storage.forces)
        reply(command, text)
        if command.player_index then log(text) end
    end)

commands.add_command("milestones-debug-print-loaded-milestones",
    "- Вывести загруженные вехи (только для администраторов).", function(command)
        if not permitted(command) then return end
        local text = serpent.block(storage.loaded_milestones)
        reply(command, text)
        if command.player_index then log(text) end
    end)

commands.add_command("milestones-set-milestone-time",
    "- Установить время незавершённой вехи: name,lower_tick,upper_tick (только для администраторов).", function(command)
        if not command.parameter then return end
        local own, force = player_force(command)
        if not own then return end
        local name, lower, upper = command.parameter:match("^%s*([^,]+),%s*([^,]+),%s*([^,]+)%s*$")
        lower, upper = tonumber(lower), tonumber(upper)
        if not name or not schema.finite(lower) or not schema.finite(upper)
            or lower < 0 or lower > upper or upper > game.tick or lower % 1 ~= 0 or upper % 1 ~= 0 then
            reply(command, {"milestones.message_invalid_time"})
            return
        end
        name = name:match("^%s*(.-)%s*$")
        local changed = completion.run(force, own, function(row)
            if row.name == name then return upper, lower end
        end, nil, 1)
        if not changed then return reply(command, {"milestones.command_not_found"}) end
        sort_milestones(own.complete_milestones)
        reset_milestones_tracker()
        refresh_gui_for_force(force)
        reply(command, {"milestones.command_set"})
    end)

commands.add_command("milestones-reset-milestone",
    "- Сбросить одну завершённую веху: name (только для администраторов).", function(command)
        if not command.parameter then return end
        local own, force = player_force(command)
        if not own then return end
        local name = command.parameter:match("^%s*(.-)%s*$")
        for i, milestone in ipairs(own.complete_milestones) do
            if milestone.name == name then
                mark_milestone_unreached(own, milestone, i)
                refresh_gui_for_force(force)
                reply(command, {"milestones.command_reset"})
                return
            end
        end
        reply(command, {"milestones.command_not_found"})
    end)

commands.add_command("milestones-reinitialize-gui",
    "- Пересоздать окно вех.", function(command)
        if command.player_index then reinitialize_player(command.player_index) end
    end)

commands.add_command("milestones-reinitialize-surfaces",
    "- Перестроить ссылки на статистику и добавить недостающие данные по незавершённым вехам (только для администраторов).", function(command)
        if not permitted(command) then return end
        remove_ignored_surface_statistics()
        reset_milestones_tracker()
        for name in pairs(storage.forces) do
            local force = game.forces[name]
            if force then
                backfill_completion_times(force)
                refresh_gui_for_force(force)
            end
        end
        reply(command, {"milestones.message_settings_backfilled"})
    end)

commands.add_command("milestones-reinitialize-storage",
    "- Инициализировать отсутствующие данные и пересоздать окна, не удаляя прогресс (только для администраторов).", function(command)
        if not permitted(command) then return end
        for _, force in pairs(game.forces) do initialize_force_if_needed(force) end
        for _, player in pairs(game.players) do reinitialize_player(player.index) end
    end)
