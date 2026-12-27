require('util')
require('__mferrari_lib__/logic')
require('__mferrari_lib__/gui')
require('__mferrari_lib__/speech-bubbles')
local settings_io = require('sign-settings')
local inputs = require('sign-inputs')
local display = require('sign-display')
local editor = require('sign-editor')
local charge = require('sign-charge')
local events = defines.events
local sign_name = 'hs_holo_sign'

local function initialize()
    storage.entity_speech = storage.entity_speech or {}
    storage.signs = storage.signs or {}
    storage.players = storage.players or {}
    storage.last_death_tick = storage.last_death_tick or 0
    storage.force_research = storage.force_research or {}
    storage.SA_items_launched = storage.SA_items_launched or {}
    storage.item_elem_type = inputs.item_type
    storage.hs_accumulators = nil
    storage.inputs, storage.sub_inputs, storage.animation = nil, nil, nil
end

local function enable_researched_signs()
    -- Do not reset a force's recipes. Only restore this mod's unlock, and only
    -- when the installed data stages actually left that effect on a researched tech.
    for _, force in pairs(game.forces) do
        local recipe = force.recipes[sign_name]
        if recipe and not recipe.enabled then
            for _, name in ipairs({'lamp', 'circuit-network', 'optics'}) do
                local technology = force.technologies[name]
                if technology and technology.researched then
                    for _, effect in pairs(technology.prototype.effects or {}) do
                        if effect.type == 'unlock-recipe' and effect.recipe == sign_name then
                            recipe.enabled = true
                            break
                        end
                    end
                end
                if recipe.enabled then break end
            end
        end
    end
end

script.on_init(function()
    initialize()
    enable_researched_signs()
end)

script.on_configuration_changed(function()
    initialize()
    for _, data in pairs(storage.signs) do settings_io.assign(data, inputs.copy(data)) end
    editor.reconcile()
    display.update(true)
end)

local function replace(entity, source)
    local data = inputs.copy(source)
    if not data then return end
    local id = entity.unit_number
    local previous = storage.signs[id]
    data.editor_revision = settings_io.replaced(previous)
    data.entity = entity
    if previous then display.clear(previous) end
    storage.signs[id] = data
    display.apply(data)
end

local filters = {{filter='name', name=sign_name}, {filter='type', type='accumulator'}}
local function built(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    if entity.type == 'accumulator' then charge.add(entity)
    elseif entity.name == sign_name and event.tags then replace(entity, event.tags.Sign_Data) end
end
for _, event in ipairs({events.on_built_entity, events.on_robot_built_entity, events.on_space_platform_built_entity,
    events.script_raised_revive, events.script_raised_built}) do
    script.on_event(event, built, filters)
end

script.on_event(events.script_raised_teleported, function(event)
    local entity = event.entity
    if not (entity and entity.valid) then return end
    if entity.type == 'accumulator' then charge.add(entity)
    elseif entity.name == sign_name then
        local data = storage.signs[entity.unit_number]
        if data then display.apply(data) end
    end
end, filters)

local function copy_settings(event)
    local target, source = event.destination, event.source
    if not (target and target.valid) then return end
    if event.name == events.on_entity_cloned and target.type == 'accumulator' then charge.add(target); return end
    if not (source and source.valid and target.name == sign_name and source.name == sign_name) or source == target then return end
    if event.name == events.on_entity_settings_pasted then
        local player = game.get_player(event.player_index)
        if not player or target.force ~= player.force then return end
    end
    local data = storage.signs[source.unit_number]
    if data then replace(target, data)
    elseif storage.signs[target.unit_number] then replace(target, {}) end
end
script.on_event(events.on_entity_cloned, copy_settings, filters)
script.on_event(events.on_entity_settings_pasted, copy_settings)

local function is_blueprint(stack)
    return stack and stack.valid and stack.valid_for_read and stack.is_blueprint
end

local function blueprint_for(event)
    if is_blueprint(event.stack) then return event.stack end
    local record = event.record
    if record and record.valid and record.type == 'blueprint' then return record end
    local player = game.get_player(event.player_index)
    if not player then return end
    local setup = player.blueprint_to_setup
    if is_blueprint(setup) then return setup end
    if is_blueprint(player.cursor_stack) then return player.cursor_stack end
end

script.on_event(events.on_player_setup_blueprint, function(event)
    if not next(storage.signs) then return end
    local blueprint = blueprint_for(event)
    if not blueprint or not blueprint.is_blueprint_setup() then return end
    local count = blueprint.get_blueprint_entity_count()
    if count == 0 then return end
    for index, entity in pairs(event.mapping.get()) do
        if index <= count and entity.valid and entity.name == sign_name then
            local data = inputs.copy(storage.signs[entity.unit_number])
            if data then blueprint.set_blueprint_entity_tag(index, 'Sign_Data', data) end
        end
    end
end)

script.on_event(events.on_post_entity_died, function(event)
    local id, ghost = event.unit_number, event.ghost
    local data = id and storage.signs[id]
    if not data then return end
    if ghost and ghost.valid and ghost.ghost_name == sign_name then
        local tags = ghost.tags or {}
        tags.Sign_Data = inputs.copy(data)
        ghost.tags = tags
    end
    display.clear(data)
    storage.signs[id] = nil
end)

script.on_event(events.on_pre_player_died, function() storage.last_death_tick = game.tick end)
script.on_event(events.on_research_started, function(event)
    storage.force_research[event.research.force.name] = nil
end)

local function set_holograms(event, off)
    if not event.player_index then
        local message = '/' .. event.name .. ': команду должен выполнить игрок-администратор.'
        localised_print(message)
        rcon.print(message)
        return
    end
    local player = game.get_player(event.player_index)
    if not (player and player.admin) then return end
    storage.all_turned_off = off
    display.update(true)
end
commands.add_command('hologram-turn-on', {'hs_all_on'}, function(event) set_holograms(event, false) end)
commands.add_command('hologram-turn-off', {'hs_all_off'}, function(event) set_holograms(event, true) end)

script.on_nth_tick(120, function(event)
    if event.tick % charge.period == 0 then charge.prune() end
    if next(storage.signs) then display.update(false) end
end)
remote.add_interface('holographic_signs', {refresh_all=function() display.update(true) end})
