if settings.startup['nanobots-auto'].value then return end

local common = require('nanobots-common')
local config = require('config')
local debug_chat = require('paranoidal-debug-chat')
local notices = require('scripts/action-notices')

local function signal(player, pdata, missing, outside)
    if settings.get_player_settings(player)['nanobots-mute-launcher'].value then return end
    if missing then
        player.play_sound{path='nano-sound-error'}
        pdata.consecutive_lack_of_targets = 0
    elseif not outside then
        local n = pdata.consecutive_lack_of_targets or 0
        if n == 1 then player.play_sound{path='nano-sound-complete'} end
        pdata.consecutive_lack_of_targets = math.min(2, n + 1)
    end
end

local function fire(player, target, constructors)
    local actor = player.character
    local ammo, name = common.ammo(actor)
    local expected = constructors and 'ammo-nano-constructors' or 'ammo-nano-levelers'
    local pdata = storage.players[player.index]
    if not (pdata and target and ammo and name == expected) then return false end
    local surface, origin = actor.surface, actor.position
    local radius = get_ammo_radius(player, ammo)
    local options = settings.get_player_settings(player)
    local classify = constructors and common.get_constructor_target_type or common.get_leveler_target_type
    local actions, missing, outside = {}, false, false
    local function collect(candidates)
        for _, entity in ipairs(candidates) do
            if entity.valid then
                local pos = entity.position
                local dx, dy = pos.x - origin.x, pos.y - origin.y
                if dx * dx + dy * dy <= radius * radius then
                    local action = classify(entity, player)
                    if action then
                        local distance = math.abs(pos.x - target.x) + math.abs(pos.y - target.y)
                        if distance <= config.MANUAL_RADIUS then
                            actions[#actions+1] = {entity=entity, action=action, distance=distance, order=#actions+1}
                        elseif not outside then
                            outside = is_valid_nanobot_target(entity, action, player)
                        end
                    end
                end
            end
        end
    end
    if constructors then
        collect(surface.find_entities_filtered{position=origin, radius=radius})
    else
        -- Simple entities include neutral rocks: search them only once.
        collect(surface.find_entities_filtered{position=origin, radius=radius, type={'tree','cliff'}, force='neutral'})
        collect(surface.find_entities_filtered{position=origin, radius=radius, type='simple-entity'})
        if options['nanobots-levelers-place-landfill'].value then
            collect(surface.find_tiles_filtered{position=origin, radius=radius, collision_mask='water_tile'})
        end
    end
    table.sort(actions, function(a, b)
        if a.distance == b.distance then return a.order < b.order end
        return a.distance < b.distance
    end)
    for _, row in ipairs(actions) do
        local entity, action = row.entity, row.action
        if is_valid_nanobot_target(entity, action, player) then
            if not has_supplies_for_nanobot_action(entity, action, player) then missing = true
            elseif perform_nanobot_action(entity, action, player) then
                ammo_drain(player, ammo, 1, expected)
                pdata.consecutive_lack_of_targets = 0
                return true
            else
                debug_chat.print('Ошибка Nanobots: действие не выполнено, тип: '..action, player)
                if not debug_chat.enabled() then notices.failed(player, action, entity) end
                return false
            end
        end
    end
    signal(player, pdata, missing, outside)
    return false
end

function constructor_ammo_fired(player, target) return fire(player, target, true) end
function leveler_ammo_fired(player, target) return fire(player, target, false) end
