local Constants = require("constants")
local Character = require("script/character_interface/character")
local Cargo = require("script/character_interface/cargo")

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

function Klient:release()
    local character = self.character
    if not character then return end
    self.character = nil
    character:clear_state()
    character:clear_remark()
end

function Klient:get_or_make_character()
    if self.character and self.character:owns_body() then return self.character end
    self:release()
    if not self.player.valid or self.player.physical_controller_type ~= defines.controllers.character then return end
    self:make_character()
    return self.character
end

function Klient:on_player_action_command(event)
    local player = self.player
    -- The input carries coordinates, not a surface. Reject a different map
    -- before clearing the current route, even when both maps share coordinates.
    if event.in_gui or player.surface ~= player.physical_surface then return end
    local character = self:get_or_make_character()
    if not character or character.surface ~= player.surface then return end
    local vehicle = character:get_vehicle()
    if vehicle and ((vehicle.type ~= "car" and vehicle.type ~= "spider-vehicle")
        or not character:is_driver(vehicle)) then return end

    character:clear_state()
    if not character:owns_body() or self.character ~= character or player.surface ~= character.surface then return end
    local position = event.cursor_position
    -- A map waypoint must not start a batch job on an object hidden by the chart.
    if player.controller_type == defines.controllers.remote or vehicle then
        character:determine_job(nil, position)
        return
    end
    player.update_selected_entity(position)
    -- Selection can synchronously invoke handlers in other mods.
    if self.character == character and character:owns_body() and player.surface == character.surface then
        character:determine_job(player.selected, position)
    end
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
    local character = self.character
    if not character or character:is_idle() then return end
    if not character:owns_body() then self:release(); return end
    local driving = character.state_stack[1]
    local vehicle = driving.type == "moving_vehicle" and driving.vehicle
    character:remark({ "abort-command" })
    character:clear_state()
    if vehicle and character:owns_body() and character:is_driver(vehicle) then
        vehicle.riding_state = {
            acceleration = should_brake(event.player_index) and defines.riding.acceleration.braking
                or defines.riding.acceleration.nothing,
            direction = defines.riding.direction.straight
        }
    end
end

function Klient:make_character()
    local player = self.player
    if not (player.connected and player.character and player.character.valid and player.character.player == player) then return end
    self.character = Character.new(player.character)
end

local on_player_action_command = function(event)
    local klient = Klient.get_or_make(event.player_index)
    if not klient then return end
    klient:on_player_action_command(event)
end

local on_player_cancel_command = function(event)
    local klient = script_data.klients[event.player_index]
    if klient then klient:on_player_cancel_command(event) end
end

local function release_player(event)
    local klient = script_data.klients[event.player_index]
    if klient then klient:release() end
end

local function check_body(event)
    local klient = script_data.klients[event.player_index]
    if klient and klient.character and not klient.character:owns_body() then klient:release() end
end

local function controller_changed(event)
    check_body(event)
    Cargo.retry(event)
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
    ["klient-cancel-w"] = on_player_walk_command,
    ["klient-cancel-a"] = on_player_walk_command,
    ["klient-cancel-s"] = on_player_walk_command,
    ["klient-cancel-d"] = on_player_walk_command,
    [Constants.events.cancel_enter] = on_player_cancel_command,

    [defines.events.on_pre_player_toggled_map_editor] = release_player,
    [defines.events.on_pre_player_left_game] = release_player,
    [defines.events.on_player_removed] = function(event)
        release_player(event)
        Cargo.remove_player(event.player_index)
        script_data.klients[event.player_index] = nil
    end,
    [defines.events.on_pre_player_died] = release_player,
    [defines.events.on_player_controller_changed] = controller_changed,
    [defines.events.on_player_driving_changed_state] = release_player,
    [defines.events.on_player_changed_surface] = check_body,
    [defines.events.on_player_changed_force] = function(event)
        release_player(event)
        Cargo.retry(event)
    end,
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
