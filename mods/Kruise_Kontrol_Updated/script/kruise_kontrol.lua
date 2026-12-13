local Constants = require("constants")
local Character = require("script/character_interface/character")

local script_data =
{
    klients = {}
}

Klient = {}
Klient.metatable =
{
    __index = Klient
}

function Klient.new(player)
    local klient =
    {
        player = player,
        index = player.index
    }

    setmetatable(klient, Klient.metatable)
    script_data.klients[player.index] = klient
    return klient
end

function Klient.get_or_make(player_index)
    local klient = script_data.klients[player_index]
    if klient and klient.player.valid then return klient end

    local player = game.get_player(player_index)
    if not player then return end

    klient = Klient.new(player)
    return klient
end

function Klient:get_or_make_character()
    if self.character then
        if self.character.entity.valid then
            return self.character
        end
        self.character = nil
    end

    self:make_character()
    return self.character
end

function Klient:on_player_action_command(event)
    local character = self:get_or_make_character()
    if not character then return end

    character:clear_state()
    local position = event.cursor_position
    self.player.update_selected_entity(position)
    character:determine_job(self.player.selected, position)
end

function Klient:on_player_enqueue_action_command(event)
    local character = self:get_or_make_character()
    if not character then return end

    local position = event.cursor_position
    self.player.update_selected_entity(position)
    local selected = self.player.selected
    character:defer_job(position, selected)
end

local function should_brake(player_index)
    local player_settings = settings.get_player_settings(player_index)
    return player_settings[Constants.settings.brake_on_cancel].value
end

function Klient:on_player_cancel_command(event)
    local character = self:get_or_make_character()
    if not character or character:is_idle() then return end

    character:remark({ "abort-command" })
    character:clear_state()

    local player = game.get_player(event.player_index)

    if player and player.vehicle then
        if should_brake(event.player_index) then
            player.riding_state = {
                acceleration = defines.riding.acceleration.braking,
                direction = defines.riding.direction.straight
            }
        else
            player.riding_state = {
                acceleration = defines.riding.acceleration.nothing,
                direction = defines.riding.direction.straight
            }
        end
    end
end

function Klient:make_character()
    if not self.player.character then return end
    self.character = Character.new(self.player.character)
end

local on_player_action_command = function(event)
    local klient = Klient.get_or_make(event.player_index)
    if not klient then return end
    klient:on_player_action_command(event)
end

local on_player_enqueue_action_command = function(event)
    local klient = Klient.get_or_make(event.player_index)
    if not klient then return end
    klient:on_player_enqueue_action_command(event)
end

local on_player_cancel_command = function(event)
    local klient = Klient.get_or_make(event.player_index)
    if not klient then return end
    klient:on_player_cancel_command(event)
end

local function on_player_walk_command(event)
    local klient = script_data.klients[event.player_index]
    if not klient or not klient.character or not klient.player.valid then return end

    local player = klient.player
    if player.controller_type ~= defines.controllers.character or player.vehicle then return end
    if klient.character.entity ~= player.character then return end

    klient:on_player_cancel_command(event)
end

local lib = {}

lib.events =
{
    [Constants.events.alt_move_to] = on_player_action_command,
    --["klient-enqueue-command"] = on_player_enqueue_action_command,
    ["klient-cancel-w"] = on_player_walk_command,
    ["klient-cancel-a"] = on_player_walk_command,
    ["klient-cancel-s"] = on_player_walk_command,
    ["klient-cancel-d"] = on_player_walk_command,
    [Constants.events.cancel_enter] = on_player_cancel_command,

    [defines.events.on_pre_player_toggled_map_editor] = on_player_cancel_command,
    [defines.events.on_pre_player_left_game] = on_player_cancel_command,
    [defines.events.on_player_removed] = function(event)
        -- Character lifetimes are tracked separately by unit number.
        script_data.klients[event.player_index] = nil
    end,
    [defines.events.on_pre_player_died] = on_player_cancel_command,
    [defines.events.on_player_changed_surface] = on_player_cancel_command,
    [defines.events.on_player_changed_force] = on_player_cancel_command,
}

lib.on_init = function()
    storage.kruise_kontrol = storage.kruise_kontrol or script_data
end

lib.on_load = function()
    script_data = storage.kruise_kontrol or script_data
    for k, klient in pairs(script_data.klients) do
        setmetatable(klient, Klient.metatable)
    end
end

return lib
