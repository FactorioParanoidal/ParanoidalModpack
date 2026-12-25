-- The list is the persistent scheduling order. The index is just an address
-- book for craft events, duplicate build notifications and exact move pairs.
local sites = require('sites')
local path = require('construction-path')
local M = {}
local function valid(entity) return entity and entity.valid end

local function remember(index, row)
    local entity = row.silo
    if not valid(entity) then return end
    local variant, stage = sites.lookup(entity.name)
    if not variant then return end
    index[entity.unit_number] = row
    if row.unpaid then return end
    row.stage = stage
    row.work_value = row.work_value or path.work(stage, variant)
    row.final_building = row.final_building or variant.final
end

function M.index()
    if not storage.rsc_site_by_unit then
        local index = {}
        for _, row in ipairs(storage.rsc_silo_under_construction) do remember(index, row) end
        storage.rsc_site_by_unit = index
    end
    return storage.rsc_site_by_unit
end

function M.record(entity)
    if valid(entity) and entity.unit_number then
        local row = M.index()[entity.unit_number]
        if row and row.silo == entity then return row end
    end
end

function M.add(entity, fields)
    local row = M.record(entity)
    if row then return row end
    row = fields or {}
    row.silo = entity
    remember(M.index(), row)
    storage.rsc_silo_under_construction[#storage.rsc_silo_under_construction + 1] = row
    return row
end

local function clear_lines(row)
    if valid(row.bar_back) then row.bar_back.destroy() end
    if valid(row.progress_bar) then row.progress_bar.destroy() end
    row.bar_back, row.progress_bar, row.bar_fraction = nil, nil, nil
end

-- Compact only outside callbacks, preserving iteration order and sites appended
-- by subscribers. A prepared copy keeps its own reference to the move record.
function M.compact()
    local list, index = storage.rsc_silo_under_construction, M.index()
    local n = 0
    for i = 1, #list do
        local row = list[i]
        if valid(row.silo) and index[row.silo.unit_number] == row then
            n = n + 1
            list[n] = row
        else
            clear_lines(row)
        end
    end
    for i = #list, n + 1, -1 do list[i] = nil end
    for unit, row in pairs(index) do if not valid(row.silo) then index[unit] = nil end end
end

local function copy_status(entity, reserved)
    entity.custom_status = {diode = defines.entity_status_diode.yellow, label = {reserved and 'rsc-copy.reserved' or 'rsc-copy.pending'}}
end

function M.cloned(event)
    local source, dest = event.source, event.destination
    if not valid(dest) or source == dest or not sites.lookup(dest.name) then return end
    if valid(source) and source.name ~= dest.name then return end
    local row = M.record(dest)
    if row and (row.unpaid or row.transfer or row.busy) then return end
    if row then
        -- A script may already have announced the destination as a fresh build.
        clear_lines(row)
        row.entry, row.keep_indestructible = nil, nil
        row.unpaid, row.cloned_from = true, source
    else
        M.add(dest, {unpaid = true, cloned_from = source})
    end
    dest.disabled_by_script, dest.minable_flag = true, false
    copy_status(dest, false)
end

local function craft_matches(entity, move)
    -- A mover may cross surfaces, but not retarget a reservation after it
    -- was made. Pin each endpoint independently. Older reservations lack this.
    local site
    if entity == move.source then
        site = move.origin
        if entity.products_finished ~= move.finished then return false end
    elseif entity == move.dest then
        site = move.destination
        if move.dest_finished ~= nil and entity.products_finished ~= move.dest_finished then return false end
    else
        return false
    end
    if site then
        local p = entity.position
        if entity.surface ~= site.surface or p.x ~= site.position.x or p.y ~= site.position.y then return false end
    end
    local recipe, quality = entity.get_recipe()
    return entity.name == move.name and entity.force == move.force and entity.quality.name == move.quality
        and (recipe and recipe.name) == move.recipe and (quality and quality.name) == move.recipe_quality
        and entity.is_crafting() == move.crafting and entity.crafting_progress == move.progress
        and entity.bonus_progress == move.bonus
end

local function available(entity)
    return valid(entity) and not entity.to_be_deconstructed() and not entity.to_be_upgraded() and not entity.item_request_proxy
end

-- The mover, not RSC, is responsible for the native cargo and the actual
-- non-refunding retirement. Source disappearance alone is never a payment.
function M.prepare(source, dest)
    local paid, copy = M.record(source), M.record(dest)
    if not paid or paid.busy or paid.unpaid or paid.transfer or not copy or not copy.unpaid
        or copy.transfer or copy.busy or copy.cloned_from ~= source or not available(source) or not available(dest) then return false end
    local recipe, quality = source.get_recipe()
    local move = {
        source = source, dest = dest, unit = source.unit_number, name = source.name,
        origin = {surface = source.surface, position = source.position},
        destination = {surface = dest.surface, position = dest.position},
        force = source.force, quality = source.quality.name, recipe = recipe and recipe.name,
        recipe_quality = quality and quality.name, crafting = source.is_crafting(),
        progress = source.crafting_progress, bonus = source.bonus_progress, finished = source.products_finished,
        -- Cloning can reset statistics. Pin its own counter, not a guessed
        -- copy of the paid total. Only finish may install the paid total.
        dest_finished = dest.products_finished,
        stage = paid.stage, work_value = paid.work_value, final_building = paid.final_building,
        entry = paid.entry, helion_settings = paid.helion_settings,
        keep_indestructible = paid.keep_indestructible and not source.destructible,
        disabled = source.disabled_by_script, minable = source.minable_flag, status = source.custom_status,
    }
    if not move.stage or not move.work_value or not craft_matches(dest, move) then return false end
    local re = remote.interfaces.RocketExplosions2
    if re and re.stage_protection_restore then
        move.restore = remote.call('RocketExplosions2', 'stage_protection_restore', source)
    end
    -- Reading protection is a cross-mod call. It may have caused another
    -- reservation, a deconstruction order or a change to the running craft.
    if not available(source) or not available(dest) or M.record(source) ~= paid or M.record(dest) ~= copy
        or paid.transfer or copy.transfer or paid.busy or copy.busy or paid.unpaid or not copy.unpaid
        or copy.cloned_from ~= source or not dest.disabled_by_script or dest.minable_flag
        or source.disabled_by_script ~= move.disabled or source.minable_flag ~= move.minable
        or paid.stage ~= move.stage or paid.work_value ~= move.work_value or paid.entry ~= move.entry
        or paid.final_building ~= move.final_building
        or not craft_matches(source, move) or not craft_matches(dest, move) then return false end
    paid.transfer, copy.transfer = move, move
    source.disabled_by_script, source.minable_flag = true, false
    dest.disabled_by_script, dest.minable_flag = true, false
    copy_status(dest, true)
    return true
end

local function cancel(move)
    local paid = move and M.record(move.source)
    if not paid or paid.transfer ~= move then return false end
    local copy = M.record(move.dest)
    if copy and copy.transfer == move then
        copy.transfer = nil
        copy_status(move.dest, false)
    end
    paid.transfer = nil
    move.source.disabled_by_script, move.source.minable_flag = move.disabled, move.minable
    return true
end

function M.cancel(entity)
    local row = M.record(entity)
    local move = row and row.transfer
    if not move or row.busy then return false end
    -- Only the mover can explicitly abandon a failed handoff after retirement.
    -- No work, mining product or claim to the old site's cargo is awarded.
    if row.unpaid and move.dest == entity and not valid(move.source) then
        row.transfer, row.cloned_from = nil, nil
        entity.disabled_by_script, entity.minable_flag = true, false
        copy_status(entity, false)
        return true
    end
    return cancel(move)
end

function M.merging(event)
    -- Prepared moves can straddle the merge, even after the paid row was compacted.
    for _, row in ipairs(storage.rsc_silo_under_construction) do
        local move = row.transfer
        if move and move.force == event.source then move.force = event.destination end
    end
    for _, held in ipairs(storage.rsc_surplus or {}) do
        if held.force == event.source then held.force = event.destination end
    end
    -- Automation is a privilege of the named force, not of its former members.
    del_list(storage.automated_forces, event.source.name)
end

function M.on_hold(row)
    if row.unpaid or row.busy then return true end
    if not row.transfer then return false end
    if valid(row.transfer.dest) then return true end
    return not cancel(row.transfer)
end

function M.finish(dest)
    local copy = M.record(dest)
    local move = copy and copy.unpaid and copy.transfer
    if not move or copy.busy or move.dest ~= dest or not move.source or move.source.valid
        or not move.force.valid or not available(dest) or not dest.disabled_by_script or dest.minable_flag
        or not craft_matches(dest, move) then return false end
    copy.stage, copy.work_value, copy.final_building = move.stage, move.work_value, move.final_building
    copy.keep_indestructible, copy.entry = move.keep_indestructible, move.entry
    copy.helion_settings = move.helion_settings
    copy.unpaid, copy.cloned_from, copy.transfer = nil, nil, nil
    dest.products_finished, dest.custom_status = move.finished, move.status
    dest.disabled_by_script, dest.minable_flag = move.disabled, move.minable
    if move.restore ~= nil then dest.destructible = move.restore end
    if copy.keep_indestructible then dest.destructible = false end
    local re = remote.interfaces.RocketExplosions2
    if move.unit and re and re.transfer_stage_protection then
        -- Payment has already transferred. Do not let a nested scenario
        -- upgrade retire the successor before the damage guard is attached.
        copy.busy = true
        local transferred, keep = remote.call('RocketExplosions2', 'transfer_stage_protection', move.unit, dest)
        copy.busy = nil
        if transferred and keep and M.record(dest) == copy then copy.keep_indestructible = true end
    end
    return true
end

function M.restart(dest)
    local copy = M.record(dest)
    if not copy or not copy.unpaid or copy.transfer or copy.busy or not available(dest) then return 'not-available' end
    if dest.has_items_inside() or dest.get_fluid_count() > 0 then return 'unload' end
    local variant = sites.lookup(dest.name)
    if not variant or not prototypes.entity[variant.machines[1]] or not dest.can_be_destroyed() then return 'not-available' end
    local surface = dest.surface
    local spec = {name = 'entity-ghost', inner_name = variant.machines[1], position = dest.position,
        direction = dest.direction, force = dest.force, quality = path.quality(dest.quality), raise_built = true}
    copy.busy = true
    local retired = dest.destroy{raise_destroy = true}
    copy.busy = nil
    if not retired then return 'not-available' end
    if not surface.valid or not spec.force.valid then return 'place-kit' end
    -- A built listener may revive the ghost immediately. Report the order
    -- once creation succeeds; an invalidated ghost is not a request for a second kit.
    spec.raise_built = false
    local ghost = surface.create_entity(spec)
    if not valid(ghost) then return 'place-kit' end
    script.raise_script_built{entity = ghost}
    return 'ordered'
end

return M
