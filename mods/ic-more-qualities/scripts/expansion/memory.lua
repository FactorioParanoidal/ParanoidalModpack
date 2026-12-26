-- Settings follow the buildings: Shift+right/left click copy, blueprints (entity tags) and
-- replacing a building by another one at the same place (fast replace, upgrade planner).
-- A machine in a production mode is a hidden twin prototype: blueprints get the original machine with the mode
-- in its tags, and applying a mode replaces the machine (the functions return the machine to continue with).
local names = require("scripts.expansion.names")
local workshop = require("scripts.expansion.workshop")
local post = require("scripts.expansion.post")
local modes = require("scripts.expansion.modes")

local M = {}
local TAG = "ic_quality"
local REPLACE_TICKS = 2

local function key_of(surface_index, position)
    return string.format("%d:%.2f:%.2f", surface_index, position.x, position.y)
end

-- Settings of a live record (works also after its entity became invalid).
local function export_record(kind, record, include_defaults)
    if kind == "workshop" then
        local settings = workshop.export_settings(record)
        if include_defaults or settings.reset_positive or settings.circuit or settings.mode ~= "normal" then
            return {workshop = settings}
        end
    elseif kind == "post" then
        return {post = post.export_settings(record)}
    elseif kind == "mode" and record.mode and record.mode ~= "normal" then
        return {mode = record.mode}
    end
end

function M.export(entity, include_defaults)
    if not (entity and entity.valid) then return nil end
    if entity.name == names.workshop then
        local record = workshop.get(entity)
        return record and export_record("workshop", record, include_defaults)
    elseif entity.name == names.post then
        local record = post.get(entity)
        return record and export_record("post", record)
    elseif modes.eligible(entity) then
        local mode = modes.mode_name(entity)
        if mode ~= "normal" then return {mode = mode} end
    end
end

-- A committed replacement may also return a warning. Keep both results:
-- the caller follows the replacement, but must not silently lose the warning.
local function apply_mode(entity, mode, hooks)
    local replacement, reason = modes.set(entity, mode, hooks and hooks.track_machine)
    return replacement or entity, reason
end

-- A late destruction notice must not overwrite a blueprint, clone or paste
-- already applied to the new building. Bind precedence to the recipient,
-- not to its coordinates (another replacement can reuse them immediately).
local function apply_device(owner, record, settings, inherited)
    if not record or type(settings) ~= "table" then return end
    if inherited then
        if record.explicit_tick and game.tick - record.explicit_tick <= REPLACE_TICKS then return end
    else
        record.explicit_tick = game.tick
        -- A handoff already waiting at this spot belongs to this recipient,
        -- not to a subsequent replacement within the same two ticks.
        M.consume(record.entity, nil, true)
    end
    owner.apply_settings(record, settings)
end

-- Applies exported settings; hooks.track_machine lets the defect scheduler follow a replaced machine.
-- Returns the building to continue with and an optional mode warning.
function M.import(entity, settings, hooks, inherited)
    if not (entity and entity.valid and type(settings) == "table") then return entity end
    if entity.name == names.workshop and settings.workshop then
        apply_device(workshop, workshop.track(entity), settings.workshop, inherited)
    elseif entity.name == names.post and settings.post then
        apply_device(post, post.track(entity), settings.post, inherited)
    elseif settings.mode and modes.eligible(entity) then
        return apply_mode(entity, settings.mode, hooks)
    end
    return entity
end

-- Settings of whatever building had this unit number (entity may already be invalid).
function M.export_unit(unit)
    for _, pair in ipairs({{"workshop", storage.ic_workshops}, {"post", storage.ic_posts}, {"mode", storage.ic_modes}}) do
        local record = pair[2] and pair[2].records[unit]
        if record then return export_record(pair[1], record) end
    end
end

-- A destroyed building leaves a ghost: robots rebuild it with the same settings.
function M.on_post_died(event)
    local ghost = event.ghost
    if not (ghost and ghost.valid and event.unit_number) then return end
    local settings = M.export_unit(event.unit_number)
    if not settings then return end
    local tags = ghost.tags or {}
    tags[TAG] = settings
    ghost.tags = tags
end

-- Returns the destination to continue with (a pasted mode may replace it).
function M.on_settings_pasted(event, hooks)
    local source, destination = event.source, event.destination
    if not (source and source.valid and destination and destination.valid) then return destination end
    if source.name == names.workshop and destination.name == names.workshop then
        local from, to = workshop.get(source), workshop.track(destination)
        if from and to then apply_device(workshop, to, workshop.export_settings(from)) end
    elseif source.name == names.post and destination.name == names.post then
        local from, to = post.get(source), post.track(destination)
        if from and to then apply_device(post, to, post.export_settings(from)) end
    elseif modes.eligible(source) and modes.eligible(destination) then
        return apply_mode(destination, modes.mode_name(source), hooks)
    end
    return destination
end

local function blueprint(stack)
    if stack and stack.valid and stack.valid_for_read and stack.is_blueprint then return stack end
end

local function blueprint_target(event, player)
    if event.record and event.record.valid then return event.record end
    -- Stack and record are independently optional in on_player_setup_blueprint.
    return blueprint(event.stack) or blueprint(player.blueprint_to_setup) or blueprint(player.cursor_stack)
end

function M.on_setup_blueprint(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local target = blueprint_target(event, player)
    if not target then return end
    local mapping = event.mapping and event.mapping.get()
    if not mapping then return end
    local twins, by_index = false, nil
    for index, entity in pairs(mapping) do
        if entity.valid then
            local settings = M.export(entity)
            local split = modes.split(entity.name)
            if settings or split then
                -- An earlier mod may already have reordered/removed blueprint entries.
                if not by_index then
                    by_index = {}
                    for _, row in pairs(target.get_blueprint_entities() or {}) do by_index[row.entity_number] = row end
                end
                local row = by_index[index]
                if row and row.name == entity.name then
                    if settings then target.set_blueprint_entity_tag(index, TAG, settings) end
                    if split then twins = true end
                end
            end
        end
    end
    if twins then M.untwin(target) end
end

-- Blueprint entities of production mode twins become their original machine (the mode stays in the tags):
-- the blueprint works without this mod and a ghost is built as the original, then switched.
function M.untwin(target)
    local entities = target.get_blueprint_entities()
    if not entities then return end
    local changed = false
    for _, entity in ipairs(entities) do
        local split = modes.split(entity.name)
        if split then
            entity.name = split.base
            local tags = entity.tags or {}
            tags[TAG] = tags[TAG] or {mode = split.mode}
            entity.tags = tags
            changed = true
        end
    end
    if changed then target.set_blueprint_entities(entities) end
end

function M.tags_of(event)
    local tags = event.tags
    return tags and tags[TAG]
end

-- Remember the settings of a destroyed building for a replacement built on the same spot.
function M.remember(kind, record)
    local settings = export_record(kind, record)
    if not (settings and record.surface_index and record.position) then return end
    if record.pending_revert then return end
    local surface = game.get_surface(record.surface_index)
    if not surface or (record.world and record.world ~= surface) then return end
    if kind == "mode" and not record.group then return end
    storage.ic_replaced = storage.ic_replaced or {}
    local force_index = record.entity.valid and record.entity.force.index or record.force_index
    storage.ic_replaced[key_of(record.surface_index, record.position)] = {
        tick = game.tick, force_index = force_index, settings = settings, world = surface,
        position = record.position, group = kind == "mode" and record.group or nil,
    }
    -- The destroyed event may arrive after the replacement was built: look for it now.
    for _, entity in pairs(surface.find_entities_filtered({position = record.position})) do
        if entity.valid and entity.unit_number and entity.unit_number ~= record.id
            and entity.position.x == record.position.x and entity.position.y == record.position.y then
            local old_id = entity.unit_number
            local replacement = M.consume(entity, M.hooks)
            if replacement and replacement.valid and replacement.unit_number ~= old_id and M.on_replaced then
                M.on_replaced(old_id, replacement)
            end
        end
    end
end

-- Returns the building to continue with (a remembered mode may replace it).
function M.consume(entity, hooks, discard_only)
    local replaced = storage.ic_replaced
    -- Called for every built furnace, container and assembler: no key string without a remembered spot.
    if not replaced or next(replaced) == nil then return entity end
    local key = key_of(entity.surface.index, entity.position)
    local entry = replaced[key]
    if not entry then return entity end
    if game.tick - entry.tick > REPLACE_TICKS or (entry.world and entry.world ~= entity.surface) then
        replaced[key] = nil
        return entity
    end
    if entry.position and (entry.position.x ~= entity.position.x or entry.position.y ~= entity.position.y) then return entity end
    if entry.force_index and entity.force.index ~= entry.force_index then return entity end
    if entry.group and entity.prototype.fast_replaceable_group ~= entry.group then return entity end
    if entry.group and modes.split(entity.name) then
        -- A placement already carrying an explicit mode wins over the retiring machine.
        replaced[key] = nil
        return entity
    end
    local settings = entry.settings
    if not ((settings.workshop and entity.name == names.workshop)
        or (settings.post and entity.name == names.post)
        or (settings.mode and modes.eligible(entity))) then
        return entity
    end
    replaced[key] = nil
    if discard_only then return entity end
    return M.import(entity, settings, hooks, true)
end

function M.on_forces_merged(event)
    for _, root in pairs({storage.ic_workshops, storage.ic_posts, storage.ic_modes}) do
        for _, record in pairs(root.records or {}) do
            if record.entity.valid then record.force_index = record.entity.force.index end
        end
    end
    for key, entry in pairs(storage.ic_replaced or {}) do
        if entry.force_index == event.source_index then storage.ic_replaced[key] = nil end
    end
end

function M.cleanup()
    local replaced = storage.ic_replaced
    if not replaced then return end
    for key, entry in pairs(replaced) do
        if game.tick - entry.tick > REPLACE_TICKS then replaced[key] = nil end
    end
end

return M
