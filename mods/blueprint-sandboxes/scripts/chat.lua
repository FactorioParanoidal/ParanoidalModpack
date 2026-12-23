-- Chat helpers to proxy messages between Sandboxes and the normal Surfaces
local Chat = {}

-- Proxy Chats between Sandbox Force <-> Original Force
---@param event EventData.on_console_chat
function Chat.OnChat(event)
    if Isolation.IsNone() then return end
    if event.player_index == nil then
        return
    end
    local player = game.get_player(event.player_index)
    local data = storage.players[event.player_index]
    if not (player and data) then return end
    -- The camera can be on a factory floor or in remote view. The force, not
    -- the camera, determines which team already received this message.
    local main, lab = game.forces[data.forceName], game.forces[data.sandboxForceName]
    if not main or not lab or main == lab or Sandbox.NameFromForce(main) ~= lab.name then return end
    local recipient
    if player.force == lab then recipient = main
    elseif player.force == main then recipient = lab end
    if not recipient then return end
    local name = player.name
    local message = name ~= "" and name .. ": " .. event.message or event.message
    recipient.print(message, {color = player.chat_color, skip = defines.print_skip.never})
end

return Chat
