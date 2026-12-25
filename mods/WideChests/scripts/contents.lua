-- Slots are linearized in the same x-then-y order for both operations. Plans are local to
-- one replacement; never store stack handles or inferred inventory sizes in a save.
local Contents = {}
local chest = defines.inventory.chest
local filters_error = 'slot-filters-do-not-fit'
local state_error = 'state-not-transferable'

local function supports_filters(proto)
    return proto.inventory_type == 'with_filters' or proto.inventory_type == 'with_filters_and_bar'
end

local function supports_bar(proto)
    return proto.inventory_type == 'with_bar' or proto.inventory_type == 'with_filters_and_bar'
end

-- A single temporary blueprint covers one solid rectangle, not the whole selected area.
-- Its entity numbers, not blueprint-local coordinates or array order, identify the ghosts.
local function ghost_records(sources)
    local first, last = sources[1], sources[#sources]
    local a, b = first.position, last.position
    local temp = game.create_inventory(1)
    local stack = temp[1]
    if not stack.set_stack{name = 'blueprint', count = 1} then temp.destroy(); return end
    local mapping = stack.create_blueprint{
        surface = first.surface, force = first.force,
        area = {{a.x - 0.01, a.y - 0.01}, {b.x + 0.01, b.y + 0.01}}
    }
    local records = {}
    for _, record in ipairs(stack.get_blueprint_entities() or {}) do
        local source = mapping[record.entity_number]
        if source and source.valid and source.name == 'entity-ghost' and source.unit_number then
            records[source.unit_number] = record
        end
    end
    temp.destroy()
    return records
end

local function equal(a, b)
    if a == b then return true end
    if type(a) ~= 'table' or type(b) ~= 'table' then return false end
    for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Only merge compatible circuit settings. The fulfilled flag is an instantaneous result,
-- not part of the circuit condition saved on the chest.
local function behavior_of(entity, logistic)
    local cb = entity.get_control_behavior()
    if not cb then return end
    local state = {
        read_contents = cb.read_contents, read_empty_slots = cb.read_empty_slots,
        empty_slots_signal = cb.empty_slots_signal, output_networks = cb.output_networks
    }
    if logistic then
        state.input_networks = cb.input_networks
        state.circuit_condition_enabled = cb.circuit_condition_enabled
        state.circuit_condition = cb.circuit_condition
        if state.circuit_condition then state.circuit_condition.fulfilled = nil end
        state.set_requests = cb.set_requests
    end
    return state
end

-- A logistic filter or named request section cannot be freely duplicated or combined.
-- Plain provider chests and empty manual request sections remain usable.
function Contents.can_retire(entity)
    if entity.item_request_proxy then return false end
    if entity.type ~= 'logistic-container' then return true end
    local trash = entity.get_inventory(defines.inventory.logistic_container_trash)
    if trash and not trash.is_empty() then return false end
    local mode = entity.prototype.logistic_mode
    if mode == 'storage' and entity.filter_slot_count > 0 and entity.get_filter(1) then return false end
    if mode == 'requester' and entity.request_from_buffers then return false end
    local requests = entity.get_logistic_sections()
    if requests then
        if requests.sections_count > 1 then return false end
        for _, section in ipairs(requests.sections) do
            if not section.is_manual or section.group ~= '' or not section.active
                or section.multiplier ~= 1 or next(section.filters) then return false end
        end
    end
    return true
end

local function describe(sources, ghost)
    local records = ghost and ghost_records(sources)
    if ghost and not records then return end
    local rows, total, limited, filtered, control, health = {}, 0, false, false, nil, 0
    for i, entity in ipairs(sources) do
        local row, state = {}
        if ghost then
            local record = records[entity.unit_number]
            if not record or record.name ~= entity.ghost_name or next(entity.tags or {})
                or next(entity.item_requests or {}) or next(record.items or {}) or next(record.tags or {}) then return end
            local request = record.request_filters
            if request and (request.request_from_buffers or request.trash_not_requested or next(request.sections or {})) then return end
            row.size = entity.ghost_prototype.get_inventory_size(chest, entity.quality)
            row.bar, row.filters = record.bar, record.filters
            row.filtered = row.filters and next(row.filters) ~= nil
            state = record.control_behavior
        else
            if not Contents.can_retire(entity) then return end
            local inv = entity.get_inventory(chest)
            if not inv then return end
            row.inv, row.size = inv, #inv
            if inv.supports_bar() then row.bar = inv.get_bar() - 1 end
            row.filtered = inv.is_filtered()
            state = behavior_of(entity, entity.type == 'logistic-container')
            health = health + (entity.get_health_ratio() or 1)
        end
        if not row.size or row.size < 1 then return end
        if row.bar and row.bar < row.size then
            limited = true
            total = total + math.max(0, row.bar)
        else
            total = total + row.size
        end
        if state then
            if control and not equal(control, state) then return end
            control = state
        end
        if row.filtered then filtered = true end
        rows[i] = row
    end
    return rows, filtered, limited and total or nil, control, health / #sources
end

local function plan_slots(plan, rows, filtered, allow_loss, overflow_error)
    local limit = plan.size * plan.count
    local offset, packed = 0, 0
    local reserved, overflow = {}, {}
    local function add(index, item, filter, owner)
        local slot = offset + index
        if not filtered then packed = packed + 1; slot = packed end
        if slot > limit then
            if filter then return false end
            overflow[#overflow + 1] = {source = item, owner = owner}
        else
            if reserved[slot] then return false end
            if filtered then reserved[slot] = true end
            local target = math.floor((slot - 1) / plan.size) + 1
            local local_slot = (slot - 1) % plan.size + 1
            if plan.ghost then
                local filters = plan.filters[target] or {}
                plan.filters[target] = filters
                filters[#filters + 1] = {index = local_slot, name = filter.name, quality = filter.quality, comparator = filter.comparator}
            else
                plan.moves[#plan.moves + 1] = {source = item, filter = filter, target = target, slot = local_slot}
            end
        end
        return true
    end
    for owner, row in ipairs(rows) do
        if plan.ghost then
            for _, filter in ipairs(row.filters or {}) do
                if filter.index < 1 or filter.index > row.size or not add(filter.index, nil, filter) then return filters_error end
            end
        elseif row.filtered or not row.inv.is_empty() then
            for i = 1, row.size do
                local stack = row.inv[i]
                local filter = row.filtered and row.inv.get_filter(i) or nil
                local item = stack.valid_for_read and stack or nil
                if (filter or item) and not add(i, item, filter, owner) then return filters_error end
            end
        end
        offset = offset + row.size
    end
    -- Preserve filter positions, even for empty slots. Only unfiltered overflow may move
    -- into a gap. The deletion option never authorizes throwing away a filter.
    local hole = filtered and 1 or limit + 1
    for _, transfer in ipairs(overflow) do
        while reserved[hole] do hole = hole + 1 end
        if hole <= limit then
            transfer.target = math.floor((hole - 1) / plan.size) + 1
            transfer.slot = (hole - 1) % plan.size + 1
            plan.moves[#plan.moves + 1] = transfer
            hole = hole + 1
        elseif allow_loss then
            plan.excess[#plan.excess + 1] = transfer
        else
            return overflow_error
        end
    end
end

function Contents.plan(sources, target, count, ghost, allow_loss, splitting)
    local rows, filtered, bar, control, health = describe(sources, ghost)
    if not rows then return nil, state_error end
    local quality = MergingChests.get_minimum_quality(sources)
    local size = target.get_inventory_size(chest, quality)
    if not size or size < 1 then return nil, state_error end
    if filtered and not supports_filters(target) then return nil, filters_error end
    if bar and bar < size * count and not supports_bar(target) then return nil, state_error end
    local plan = {quality = quality, size = size, count = count, ghost = ghost, control = control,
        health = health, moves = {}, excess = {}, filters = {}, bars = {}}
    if bar then
        for i = 1, count do
            if bar < size then plan.bars[i] = bar end
            bar = math.max(0, bar - size)
        end
    end
    local reason = plan_slots(plan, rows, filtered, allow_loss,
        splitting and 'items-would-be-deleted-split' or 'items-would-be-deleted-merge')
    if reason then return nil, reason end
    return plan
end

local function apply_behavior(entity, state)
    if not state then return true end
    local cb = entity.get_or_create_control_behavior()
    if not cb then return false end
    if state.output_networks then cb.output_networks = state.output_networks end
    if state.input_networks then cb.input_networks = state.input_networks end
    if state.empty_slots_signal then cb.empty_slots_signal = state.empty_slots_signal end
    cb.read_empty_slots = state.read_empty_slots
    cb.read_contents = state.read_contents
    if entity.type == 'logistic-container' then
        if state.circuit_condition then cb.circuit_condition = state.circuit_condition end
        cb.circuit_condition_enabled = state.circuit_condition_enabled
        if state.set_requests then cb.set_requests = true end
    end
    return true
end

function Contents.prepare(plan, targets)
    if plan.ghost then return true end
    local inventories = {}
    plan.inventories = inventories
    for i, target in ipairs(targets) do
        local inv = target.get_inventory(chest)
        if not inv or #inv ~= plan.size or inv.is_filtered() or not inv.is_empty() then return false end
        if plan.bars[i] and not inv.supports_bar() then return false end
        if plan.health < 1 and target.max_health then target.health = target.max_health * plan.health end
        if not apply_behavior(target, plan.control) then return false end
        inventories[i] = inv
    end
    for _, move in ipairs(plan.moves) do
        local inv = inventories[move.target]
        if move.filter and (not inv.supports_filters() or not inv.set_filter(move.slot, move.filter)) then return false end
        move.destination = inv[move.slot]
    end
    return true
end

-- Hold only the stacks that the player explicitly allowed us to discard.
-- Publishing a replacement is not yet a successful retirement of its sources.
local function reserve_excess(plan)
    if not plan.excess[1] then return end
    local held, page_size = {}, 256
    plan.held = held
    for i, move in ipairs(plan.excess) do
        local slot = (i - 1) % page_size + 1
        if slot == 1 then held[#held + 1] = game.create_inventory(math.min(page_size, #plan.excess - i + 1)) end
        move.destination = held[#held][slot]
        plan.moves[#plan.moves + 1] = move
    end
end

local function vacant(stack)
    return stack and stack.valid and not stack.valid_for_read
end

function Contents.transfer(plan)
    reserve_excess(plan)
    for i, move in ipairs(plan.moves) do
        if move.source and (not move.source.valid or not move.source.valid_for_read
            or not vacant(move.destination) or not move.destination.swap_stack(move.source)) then
            local restored = true
            for j = i - 1, 1, -1 do
                local prev = plan.moves[j]
                if prev.source and (not vacant(prev.source) or not prev.destination.valid
                    or not prev.source.swap_stack(prev.destination)) then restored = false end
            end
            return false, restored and 'transfer-failed' or 'recovery-needed'
        end
    end
    -- A bar may cover occupied slots. Recreate it only after those original
    -- stacks have moved, but before any subscriber sees the new inventories.
    if plan.inventories then
        for i, bar in pairs(plan.bars) do plan.inventories[i].set_bar(bar + 1) end
        plan.inventories = nil
    end
    return true
end

local function drop_excess(stack, surface, position, force)
    if not (surface.valid and force.valid) then return end
    local remaining, name, quality = stack.count, stack.name, stack.quality.name
    local dropped = surface.spill_item_stack{position = position, stack = stack, force = force,
        allow_belts = false, drop_full_stack = true}
    for _, entity in pairs(dropped or {}) do
        local item = entity.valid and entity.stack
        if item and item.valid_for_read and item.name == name and item.quality.name == quality then
            remaining = remaining - item.count
        end
    end
    if not stack.valid_for_read then return end
    if remaining <= 0 then stack.clear() elseif remaining < stack.count then stack.count = remaining end
end

-- A failed operation may have no surviving source. A player can retry one
-- private page at its original location, never at the player's cursor. This
-- path has no access to the contents of successful or published replacements.
function Contents.recover(event)
    local player = event.player_index and game.get_player(event.player_index)
    if not player then return end
    local actor = player.character
    if not MergingChests.can_use_tool(player) or player.controller_type ~= defines.controllers.character
        or not (actor and actor.valid and actor.force == player.force) then
        player.print({'wide-chest-recovery.permission'})
        return
    end
    local pages, p = storage.wide_chest_recovery, actor.position
    for i, page in ipairs(pages or {}) do
        if page.force == actor.force and page.surface == actor.surface and page.inventory.valid
            and (p.x - page.position.x)^2 + (p.y - page.position.y)^2 <= 144 then
            local inventory = page.inventory
            for slot = 1, #inventory do
                local stack = inventory[slot]
                if stack.valid_for_read then drop_excess(stack, page.surface, page.position, page.force) end
            end
            if inventory.is_empty() then
                table.remove(pages, i)
                inventory.destroy()
                if #pages == 0 then storage.wide_chest_recovery = nil end
                player.print({'wide-chest-recovery.dropped'})
            else
                -- Do not let a blocked page hide the next nearby site.
                if i < #pages then table.remove(pages, i); pages[#pages + 1] = page end
                player.print({'wide-chest-recovery.pending'})
            end
            return
        end
    end
    player.print({'wide-chest-recovery.none'})
end

-- Only a still-owned source can receive its own excess. A listener may have
-- refilled the old slot; don't evict that stack or overwrite a new filter. Scan
-- free, accessible, unfiltered slots at most once per source, not per stack.
local function return_excess(move, stack, original, cursors)
    local entity = original(move.owner)
    if not entity then return end
    if vacant(move.source) and move.source.swap_stack(stack) then return end
    local inv = entity.get_inventory(chest)
    if not (inv and inv.valid) then return end
    local last = inv.supports_bar() and inv.get_bar() - 1 or #inv
    local filtered = inv.is_filtered()
    for i = cursors[move.owner] or 1, last do
        cursors[move.owner] = i + 1
        local slot = inv[i]
        if vacant(slot) and (not filtered or not inv.get_filter(i)) and slot.swap_stack(stack) then return end
    end
end

-- Never undo a published transfer. Only the private, still-unpublished excess
-- is returned to the original source or placed on the original surface.
function Contents.settle(plan, committed, surface, position, force, original)
    if not plan.held then return true end
    if not committed then
        local cursors = {}
        for _, move in ipairs(plan.excess) do
            local stack = move.destination
            if stack.valid_for_read then return_excess(move, stack, original, cursors) end
            if stack.valid_for_read then drop_excess(stack, surface, position, force) end
        end
    end
    local resolved = true
    for _, inventory in ipairs(plan.held) do
        if committed or inventory.is_empty() then inventory.destroy()
        else
            resolved = false
            local retained = storage.wide_chest_recovery or {}
            storage.wide_chest_recovery = retained
            retained[#retained + 1] = {inventory = inventory, tick = game.tick, surface = surface, position = position, force = force}
            log('WideChests: undelivered excess retained at tick ' .. game.tick)
        end
    end
    return resolved
end

return Contents
