local Contents = require('scripts.contents')
local Wires = require('scripts.wires')
local Replace = {}

local function kind(entity, ghost)
    if ghost then return entity.ghost_name, entity.ghost_type end
    return entity.name, entity.type
end

local function matches(entity, op, name, position)
    if not (entity.valid and op.surface.valid and op.force.valid) or entity.surface ~= op.surface
        or entity.force ~= op.force or (entity.name == 'entity-ghost') ~= op.ghost then return false end
    local current, class = kind(entity, op.ghost)
    if current ~= name or class ~= op.proto.type then return false end
    local p = entity.position
    return p.x == position.x and p.y == position.y
end

local function replaceable(entity, op)
    if not entity.can_be_destroyed() or entity.to_be_deconstructed() or entity.to_be_upgraded() then return false end
    if op.ghost then return true end
    return entity.minable and entity.operable
end

-- The two directions share indexing, permissions, quality, plan and notification order.
-- Coordinates are exact tile centers, including on the negative side of an axis.
local function positions(shape, center, split)
    if not split then return {center} end
    local out = {}
    local x0, y0 = center.x - (shape.w - 1) / 2, center.y - (shape.h - 1) / 2
    for dx = 0, shape.w - 1 do
        for dy = 0, shape.h - 1 do out[#out + 1] = {x = x0 + dx, y = y0 + dy} end
    end
    return out
end

local function sources_ready(op, retiring)
    for i, entity in ipairs(op.sources) do
        if not matches(entity, op, op.source_name, op.originals[i]) or not replaceable(entity, op) then return false end
        if retiring then
            if op.ghost then
                if next(entity.tags or {}) or next(entity.item_requests or {}) then return false end
            else
                local inv = entity.get_inventory(defines.inventory.chest)
                if not inv or not inv.is_empty() or not Contents.can_retire(entity) then return false end
            end
        end
    end
    return true
end

local function authorized(op)
    local player = op.player
    return op.force.valid and op.surface.valid and MergingChests.can_use_tool(player)
        and player.connected and player.force == op.force and player.surface == op.surface
        and (not op.plan.excess[1] or player.mod_settings[MergingChests.setting_names.allow_delete_items].value)
end

local function target_ready(op, i)
    local entity = op.targets[i]
    return entity and matches(entity, op, op.proto.name, op.positions[i]) and entity.quality.name == op.plan.quality.name
end

local function targets_ready(op)
    if #op.targets ~= #op.positions then return false end
    for i = 1, #op.targets do if not target_ready(op, i) then return false end end
    return true
end

-- Unpublished entities only. In particular never remove a replacement still holding a
-- physical stack if an unexpected failed swap also prevented the reverse swap.
local function discard(op)
    local clean = true
    for i, entity in ipairs(op.targets) do
        if entity.valid and not target_ready(op, i) then clean = false
        elseif entity.valid then
            local inv = not op.ghost and entity.get_inventory(defines.inventory.chest)
            if (inv and not inv.is_empty()) or (not op.ghost and not Contents.can_retire(entity))
                or (op.ghost and (next(entity.tags or {}) or next(entity.item_requests or {})))
                or not entity.destroy() then clean = false end
        end
    end
    return clean
end

local function stage(op)
    local plan = op.plan
    for i, position in ipairs(op.positions) do
        if not authorized(op) then return 'transfer-failed' end
        local spec = {
            name = op.ghost and 'entity-ghost' or op.proto.name, position = position,
            force = op.force, quality = plan.quality, preserve_ghosts_and_corpses = true,
            raise_built = false, create_build_effect_smoke = false
        }
        if op.ghost then
            spec.inner_name = op.proto.name
            spec.bar, spec.filters, spec.control_behavior = plan.bars[i], plan.filters[i], plan.control
        end
        local entity = op.surface.create_entity(spec)
        if not (entity and entity.valid) then return 'transfer-failed' end
        op.targets[i] = entity
        if not authorized(op) or not target_ready(op, i) then return 'transfer-failed' end
        if not op.ghost then entity.last_user = op.player end
    end
    if not authorized(op) or not sources_ready(op, false) or not targets_ready(op) then return 'transfer-failed' end
    if not Contents.prepare(plan, op.targets) then return 'slot-filters-do-not-fit' end
    local connected, failure = Wires.attach(op.sources, op.targets, op.splitting and op.shape.h or 1)
    if not connected then return failure or 'connection-failed' end
    local moved, reason = Contents.transfer(plan)
    if not moved then return reason end
end

local function publish(op)
    -- After this boundary other mods may own the contents or remove an entity. Never
    -- execute a speculative rollback or delete a newly filled source after a callback.
    for i, entity in ipairs(op.targets) do
        -- A split has one source. Check it and the handoff endpoints at each
        -- notification without rescanning the entire rectangle per chest.
        if not authorized(op) or not target_ready(op, i) or not sources_ready(op, true) then return false end
        script.raise_script_built{entity = entity}
        if not target_ready(op, i) then return false end
    end
    if not (authorized(op) and targets_ready(op) and sources_ready(op, true)) then return false end
    local event = op.splitting and MergingChests.on_chest_split_event_name or MergingChests.on_chest_merged_event_name
    -- A subscriber may sort or clear its payload. Keep the private source
    -- order used for retirement and overflow ownership out of that payload.
    local split = {}
    for i, entity in ipairs(op.splitting and op.targets or op.sources) do split[i] = entity end
    script.raise_event(event, {
        player_index = op.player.index, surface = op.surface, is_ghost = op.ghost,
        merged_chest = op.splitting and op.sources[1] or op.targets[1],
        split_chests = split
    })
    if not (authorized(op) and targets_ready(op) and sources_ready(op, true)) then return false end
    for i, entity in ipairs(op.sources) do
        if not authorized(op) or not matches(entity, op, op.source_name, op.originals[i]) or not replaceable(entity, op) then return false end
        if not op.ghost then
            local inv = entity.get_inventory(defines.inventory.chest)
            if not inv or not inv.is_empty() or not Contents.can_retire(entity) then return false end
        elseif next(entity.tags or {}) or next(entity.item_requests or {}) then return false end
        if not entity.destroy{raise_destroy = true} then return false end
        if not authorized(op) or not targets_ready(op) then return false end
    end
    return true
end

function Replace.run(player, surface, sources, shape, center, ghost, splitting)
    if not (surface.valid and MergingChests.can_use_tool(player) and player.connected and player.surface == surface) then return false end
    local proto = prototypes.entity[splitting and shape.base or shape.name]
    if not proto or (proto.type ~= 'container' and proto.type ~= 'logistic-container') then return end
    local op = {
        player = player, force = player.force, surface = surface, ghost = ghost, splitting = splitting,
        proto = proto, shape = shape, source_name = splitting and shape.name or shape.base,
        originals = positions(shape, center, not splitting), positions = positions(shape, center, splitting),
        sources = sources, targets = {}
    }
    if #sources ~= #op.originals or not sources_ready(op, false) then
        return MergingChests.notify(player, 'state-not-transferable', center)
    end
    local allow_loss = player.mod_settings[MergingChests.setting_names.allow_delete_items].value
    local plan, reason = Contents.plan(sources, proto, #op.positions, ghost, allow_loss, splitting)
    if not plan then return MergingChests.notify(player, reason, center) end
    op.plan = plan
    reason = stage(op)
    local committed = not reason and publish(op)
    if reason then
        if not discard(op) then reason = 'recovery-needed' end
    elseif not committed then reason = 'recovery-needed' end
    local settled = Contents.settle(plan, committed, surface, center, op.force, function(i)
        local source = op.sources[i]
        if matches(source, op, op.source_name, op.originals[i]) then return source end
    end)
    if not settled then reason = 'excess-retained' end
    if reason and player.valid and player.force == op.force then
        MergingChests.notify(player, reason, center, surface)
    elseif reason and op.force.valid and surface.valid and (reason == 'recovery-needed' or not settled) then
        -- An event may have reassigned the tool user; the original owner is
        -- still the only force that can recover this private overflow.
        op.force.print({'', {'flying-text.' .. MergingChests.prefix_with_modname(reason)},
            ' [gps=', center.x, ',', center.y, ',', surface.name, ']'})
    end
    if reason == 'recovery-needed' or not settled then return false end
    -- An ordinary refusal does not block unrelated rectangles in the selection.
    if committed then return true end
end

return Replace
