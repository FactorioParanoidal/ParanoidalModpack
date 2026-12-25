local connections = require("connections")
local defaults = {}
for _, entry in ipairs(require("config")) do
    local prototype = prototypes.entity[entry.name]
    if prototype and prototype.type == "valve" then
        defaults[entry.name] = prototype.valve_mode ~= "one-way" and prototype.valve_threshold or false
    end
end

local function threshold_default(entity)
    if not (entity and entity.valid) then return nil end
    return defaults[entity.type == "entity-ghost" and entity.ghost_name or entity.name]
end

local function percentage(entity, default)
    return math.floor((entity.valve_threshold_override or default) * 100 + 0.5)
end

-- Labels are private to the viewer. Keep the per-tick listener while anyone
-- watches a threshold, including when a different mod changes that threshold.
local on_label_tick
local listening = false
local function sync_listener()
    local needed = not not (storage.labels and next(storage.labels))
    if needed == listening then return end
    script.on_event(defines.events.on_tick, needed and on_label_tick or nil)
    listening = needed
end

local function remove(index)
    local label = storage.labels[index]
    if not label then return end
    if label.object and label.object.valid then label.object.destroy() end
    storage.labels[index] = nil
end

local function draw(index, entity, default)
    local percent = percentage(entity, default)
    storage.labels[index] = {
        valve = entity, default = default, percent = percent, surface = entity.surface_index,
        object = rendering.draw_text{
            text = percent .. "%", surface = entity.surface, target = entity,
            color = {1, 1, 1, 0.8}, scale = 1.5, alignment = "center",
            vertical_alignment = "middle", players = {index},
        },
    }
end

local function select_valve(event)
    local index = event.player_index
    local player = game.get_player(index)
    local entity = player and player.connected and player.selected
    local default = threshold_default(entity)
    local label = storage.labels[index]
    if not label and not default then return end
    if label and label.valve == entity and default and label.object.valid and label.surface == entity.surface_index then return end
    remove(index)
    if default then draw(index, entity, default) end
    sync_listener()
end

on_label_tick = function()
    local changed = false
    for index, label in pairs(storage.labels) do
        local entity = label.valve
        local player = game.get_player(index)
        if not (entity.valid and player and player.connected and player.selected == entity) then
            remove(index)
            changed = true
        elseif not (label.object and label.object.valid) or label.surface ~= entity.surface_index then
            local default = threshold_default(entity)
            remove(index)
            if default then draw(index, entity, default) end
            changed = true
        else
            local percent = percentage(entity, label.default)
            if percent ~= label.percent then
                label.object.text = percent .. "%"
                label.percent = percent
            end
        end
    end
    if changed then sync_listener() end
end

local events = defines.events
script.on_event({events.on_selected_entity_changed, events.on_player_joined_game,
    events.on_player_changed_force, events.on_player_changed_surface}, select_valve)
script.on_event({events.on_player_left_game, events.on_player_removed}, function(event)
    remove(event.player_index)
    sync_listener()
end)

local function change_threshold(event, step)
    if event.in_gui then return end
    local player = game.get_player(event.player_index)
    local entity = player and player.selected
    local default = threshold_default(entity)
    if default == nil or player.force ~= entity.force then return end
    if not default then
        player.create_local_flying_text{text = {"valves.configuration-doesnt-support-thresholds"}, create_at_cursor = true}
        return
    end
    -- Preserve the one-percent precision of the startup setting. For instance,
    -- increasing 63% and then decreasing it should go through 73%, not 70%.
    local current = percentage(entity, default)
    local next_value = math.max(0, math.min(100, current + step))
    if next_value == current then return end
    entity.valve_threshold_override = next_value / 100
    entity.create_build_effect_smoke()
end
script.on_event("valves-threshold-plus", function(event) change_threshold(event, 10) end)
script.on_event("valves-threshold-minus", function(event) change_threshold(event, -10) end)

local function reset_labels()
    rendering.clear(script.mod_name)
    storage.labels = {}
    for _, player in pairs(game.connected_players) do
        local entity = player.selected
        local default = threshold_default(entity)
        if default then draw(player.index, entity, default) end
    end
    sync_listener()
end
script.on_init(reset_labels)
script.on_load(sync_listener)
script.on_configuration_changed(function()
    reset_labels()
    connections.report_all()
end)
