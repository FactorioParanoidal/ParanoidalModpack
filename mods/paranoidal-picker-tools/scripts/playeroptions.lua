local events = require('utils/events')
local color = require('utils/color')
local fields = {['picker-chat-color'] = 'chat_color', ['picker-character-color'] = 'color'}

local function alt_mode(player)
    if player.mod_settings['picker-alt-mode-default'].value then
        player.game_view_settings.show_entity_info = true
    end
end

local function apply_colors(player)
    local options = player.mod_settings
    for key, field in pairs(fields) do
        local value = options[key].value
        if value ~= 'default' then player[field] = color.get(value) end
    end
end

events.on(defines.events.on_player_created, function(event)
    apply_colors(game.get_player(event.player_index))
end)
events.on(defines.events.on_player_joined_game, function(event)
    local player = game.get_player(event.player_index)
    alt_mode(player)
    apply_colors(player)
end)
events.on(defines.events.on_cutscene_cancelled, function(event)
    alt_mode(game.get_player(event.player_index))
end)
events.on('on_configuration_changed', function(event)
    local change = event.mod_changes and event.mod_changes[script.mod_name]
    if change and not change.old_version then
        for _, player in pairs(game.players) do apply_colors(player) end
    end
end)
events.on(defines.events.on_runtime_mod_setting_changed, function(event)
    local field = fields[event.setting]
    if not field or not event.player_index then return end
    local player = game.get_player(event.player_index)
    if player then player[field] = color.get(player.mod_settings[event.setting].value) end
end)
