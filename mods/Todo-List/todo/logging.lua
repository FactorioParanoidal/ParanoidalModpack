local function format_message(message, block_prefix)
    if block_prefix then return block_prefix .. serpent.block(message) end
    if type(message) == 'table' then
        return serpent.dump(message) .. ' [' .. #message .. ']'
    end
    return "" .. message
end

-- A prefix (including "") requests a block dump, once for all interested players.
function todo.log(message, block_prefix)
    if not game then
        error(serpent.dump(format_message(message, block_prefix), { compact = false, nocode = true, indent = ' ' }))
    end
    local text
    for _, p in pairs(game.players) do
        if todo.show_log(p) then
            text = text or format_message(message, block_prefix)
            p.print(text)
        end
    end
end

function todo.show_log(player)
    return settings.get_player_settings(player)["todolist-show-log"].value
end
