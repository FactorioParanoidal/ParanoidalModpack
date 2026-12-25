--[[ Copyright (c) 2022 npc_strider, ickputzdirwech
	* Original mod by npc_strider.
	* For direct use of code or graphics, credit is appreciated and encouraged. See LICENSE.txt for more information.
	* This mod may contain modified code sourced from base/core Factorio.
	* This mod has been modified by ickputzdirwech.
]]

-- Keep shortcut state derived from the current wearer and seat. Synchronizing
-- a shortcut never changes an equipment grid, a request or a research effect.
local sync = {}
local kinds = {"night-vision-equipment", "belt-immunity-equipment", "active-defense-equipment"}

local function enabled(name)
    local option = settings.startup[name]
    return option and option.value and prototypes.shortcut[name] ~= nil
end

local function set(player, name, available, toggled)
    if not enabled(name) then return end
    available = not not available
    player.set_shortcut_available(name, available)
    player.set_shortcut_toggled(name, available and not not toggled)
end

function sync.armor(player)
    local wearer = player.character or player
    local armor = wearer.get_inventory(defines.inventory.character_armor)
    local stack = armor and armor.valid and #armor > 0 and armor[1]
    local grid = stack and stack.valid_for_read and stack.grid
    if grid and grid.valid and grid.width > 0 then return grid end
end

function sync.counterpart(equipment)
    if not equipment.valid then return end
    local name, kind = equipment.name, equipment.type
    if kind ~= "night-vision-equipment" and kind ~= "belt-immunity-equipment" and kind ~= "active-defense-equipment" then return end
    local disabled = name:sub(1, 9) == "disabled-"
    local other = disabled and name:sub(10) or ("disabled-" .. name)
    local proto = prototypes.equipment[other]
    if not proto or proto.type ~= kind then return end
    if kind == "active-defense-equipment" and not (disabled and proto or equipment.prototype).automatic then return end
    return other, disabled
end

function sync.equipment(player)
    local grid = sync.armor(player)
    local available, active = {}, {}
    if grid then
        for _, piece in ipairs(grid.equipment) do
            local other, disabled = sync.counterpart(piece)
            if other then
                available[piece.type] = true
                if not disabled then active[piece.type] = true end
            end
        end
    end
    for _, kind in ipairs(kinds) do set(player, kind, available[kind], active[kind]) end
    return grid, active
end

function sync.vehicle(player)
    local vehicle = player.driving and player.vehicle
    if not (vehicle and vehicle.valid) then vehicle = nil end
    local kind = vehicle and vehicle.type
    local spider = kind == "spider-vehicle"
    local car = kind == "car" or spider
    local train = vehicle and vehicle.train
    local point = vehicle and (car or train) and vehicle.get_requester_point()
    if not (point and point.valid) then point = nil end
    local grid = vehicle and (car or train) and vehicle.grid
    local targeting = spider and vehicle.vehicle_automatic_targeting_parameters
    set(player, "driver-is-gunner", car, car and vehicle.driver_is_gunner)
    set(player, "targeting-with-gunner", spider, targeting and targeting.auto_target_with_gunner)
    set(player, "targeting-without-gunner", spider, targeting and targeting.auto_target_without_gunner)
    set(player, "train-mode-toggle", train and train.valid, train and train.valid and train.manual_mode)
    set(player, "vehicle-logistic-requests", point, point and point.enabled)
    set(player, "vehicle-trash-not-requested", point, point and point.trash_not_requested)
    set(player, "vehicle-logistics-while-moving", grid, grid and vehicle.enable_logistics_while_moving)
end

function sync.personal(player)
    if not enabled("player-trash-not-requested") then return end
    local point = (player.character or player).get_requester_point()
    player.set_shortcut_toggled("player-trash-not-requested", not not (point and point.valid and point.trash_not_requested))
end

function sync.all(player)
    if not (player and player.valid) then return end
    sync.equipment(player)
    sync.vehicle(player)
    sync.personal(player)
    if settings.startup["ick-compatibility-mode"].value then
        for _, name in ipairs({"tree-killer", "rail-block-visualization-toggle", "player-trash-not-requested"}) do
            if enabled(name) then player.set_shortcut_available(name, true) end
        end
        if settings.startup["artillery-toggle"].value ~= "disabled" and prototypes.shortcut["artillery-jammer-tool"] then
            player.set_shortcut_available("artillery-jammer-tool", true)
        end
    end
    if enabled("flashlight-toggle") then
        local character = player.character
        player.set_shortcut_toggled("flashlight-toggle", not not (character and character.valid and character.is_flashlight_enabled()))
    end
    if enabled("minimap") then player.set_shortcut_toggled("minimap", player.minimap_enabled) end
    if enabled("rail-block-visualization-toggle") then
        player.set_shortcut_toggled("rail-block-visualization-toggle", player.game_view_settings.show_rail_block_visualisation)
    end
end

script.on_event({defines.events.on_player_created, defines.events.on_player_joined_game,
    defines.events.on_player_respawned, defines.events.on_player_controller_changed,
    defines.events.on_player_toggled_map_editor}, function(event)
    sync.all(game.get_player(event.player_index))
end)

return sync
