-- Player Searchlight, originally adapted from Searching-flashlights by RK84.
local events = require('utils/events')
local lib = require('utils/lib')
local atan2, floor, turns = math.atan2, math.floor, 8 / math.pi

events.on(defines.events.on_selected_entity_changed, function(event)
    local player, data = lib.get_player(event.player_index)
    if event.tick - (data.last_sel_tick or 0) < 10 then return end
    local selected = player.selected
    if not selected or not player.mod_settings['picker-search-light'].value then return end
    local body = player.character
    if not body or player.controller_type ~= defines.controllers.character or player.vehicle or body.walking_state.walking then return end
    if body.surface_index ~= selected.surface_index then return end
    local from, to = body.position, selected.position
    local dx, dy = to.x - from.x, from.y - to.y
    if dx == 0 and dy == 0 then return end
    body.direction = floor(atan2(dx, dy) * turns + 0.5) % 16
    data.last_sel_tick = event.tick
end)
