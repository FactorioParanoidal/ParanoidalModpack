-------------------------------------------------------------------------------
--[Paranoidal Picker Tools]-- Picker Extended Reborn + Item Count, Belt Reverser, Belt Brush, Dollies
-------------------------------------------------------------------------------
-- Every part registers its handlers with utils/events; events.finish() at the end makes one engine
-- registration per event for the whole mod.
local events = require('utils/events')

--(( Player data ))--
-- storage.players[index] = {index, name, force, ...}, as the kry_stdlib Player module kept it.
local function new_player_data(player)
    return {index = player.index, name = player.name, force = player.force.name}
end

local function remember_player(player)
    storage.players = storage.players or {}
    local pdata = storage.players[player.index]
    if not pdata then
        storage.players[player.index] = new_player_data(player)
    else
        pdata.name, pdata.force = player.name, player.force.name
    end
end
events.on('on_init', function()
    storage.players = storage.players or {}
    for _, player in pairs(game.players) do remember_player(player) end
end)
events.on({defines.events.on_player_created, defines.events.on_player_changed_force}, function(event)
    local player = game.get_player(event.player_index)
    if player then remember_player(player) end
end)
events.on(defines.events.on_player_removed, function(event)
    storage.players[event.player_index] = nil
end)
--))

--(( Picker Extended Scripts ))--
-- taken from Picker Extended
require('scripts/playeroptions')
require('scripts/searchlight')
require('scripts/reviver')
require('scripts/qualityscroll')-- NEW: Scrolls through quality of held item, if possible
require('scripts/planners')

-- taken from Picker Inventory Tools
require('scripts/zapper')
require('scripts/copychest')
require('scripts/chestlimit')
require('scripts/inventorysort')

-- taken from Picker Belt Tools
require('scripts/autocircuit')  -- why was this part of Picker Belt Tools?
--)) Picker Scripts ((--

--(( Merged mods ))--
require('scripts/itemcount')    -- Yemto's Item Count
require('scripts/beltreverser') -- Belt Reverser 2.0
require('scripts/beltbrush')    -- Belt Brush (Reforged)
require('scripts/dollies')      -- Even Pickier Dollies
--))

--(( Remote Interfaces ))--
local interface = require('utils/interface')
-- Allocate after Dollies. Subscribers receive one event per completed segment, not per key press or tile.
local belt_reversed = script.generate_event_name()
function interface.get_belt_reversed_event() return belt_reversed end
remote.add_interface(script.mod_name, interface) --))

events.finish()
