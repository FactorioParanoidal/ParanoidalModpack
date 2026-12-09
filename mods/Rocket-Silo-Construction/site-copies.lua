-- The machine, its inventories and its paid construction are distinct. A native
-- clone creates a second machine, not a second payment or a certificate of a move.
local M = {}

local function valid(e) return e and e.valid end

function M.record(entity)
    if not valid(entity) then return end
    for _, row in ipairs(storage.rsc_silo_under_construction) do
        if row.silo == entity then return row end
    end
end

local function first_stage(name)
    local suffix = name:match("^rsc%-silo%-stage[1-6](.*)$")
    if suffix == "" or suffix == "-serlp" or suffix == "-sesprs" then return "rsc-silo-stage1" .. suffix end
end

function M.cloned(event)
    local source, dest = event.source, event.destination
    if not valid(dest) or source == dest or not first_stage(dest.name) then return end
    if valid(source) and source.name ~= dest.name then return end
    if M.record(dest) then return end
    local row = {silo = dest, unpaid = true, cloned_from = source}
    table.insert(storage.rsc_silo_under_construction, row)
    dest.disabled_by_script = true
    dest.minable_flag = false -- mining a copy must not refund an excavation kit
    dest.custom_status = {diode = defines.entity_status_diode.yellow, label = {"rsc-copy.pending"}}
end

-- No timeout or coordinate matching. A mover names the exact live pair, takes
-- custody of its physical contents, retires the source without a mining refund,
-- then calls finish_site_move(destination). A failed move can be cancelled.
local function craft_matches(e, t)
    local recipe, quality = e.get_recipe()
    return e.name == t.name and e.force == t.force and e.quality.name == t.quality
        and (recipe and recipe.name) == t.recipe and (quality and quality.name) == t.recipe_quality
        and e.is_crafting() == t.crafting and e.crafting_progress == t.progress and e.bonus_progress == t.bonus
end

function M.prepare(source, dest)
    local paid, copy = M.record(source), M.record(dest)
    if not paid or paid.unpaid or paid.transfer or not copy or not copy.unpaid or copy.transfer or copy.cloned_from ~= source then return false end
    local recipe, quality = source.get_recipe()
    local t = {source = source, dest = dest, name = source.name, force = source.force, quality = source.quality.name,
        recipe = recipe and recipe.name, recipe_quality = quality and quality.name, crafting = source.is_crafting(),
        progress = source.crafting_progress, bonus = source.bonus_progress, finished = source.products_finished,
        stage = paid.stage, work_value = paid.work_value, final_building = paid.final_building,
        disabled = source.disabled_by_script, minable = source.minable_flag, status = source.custom_status}
    if not t.stage or not t.work_value or not craft_matches(dest, t) then return false end
    paid.transfer, copy.transfer = t, t
    source.disabled_by_script, source.minable_flag = true, false
    return true
end

local function cancel(t)
    local paid = t and M.record(t.source)
    if not paid or not paid.transfer or paid.transfer.dest ~= t.dest then return false end
    local copy = M.record(t.dest)
    if copy and copy.transfer and copy.transfer.source == t.source then copy.transfer = nil end
    paid.transfer = nil
    t.source.disabled_by_script, t.source.minable_flag = t.disabled, t.minable
    return true
end

function M.cancel(entity)
    local row = M.record(entity)
    return row and cancel(row.transfer) or false
end

function M.on_hold(row)
    if row.unpaid then return true end
    if not row.transfer then return false end
    if valid(row.transfer.dest) then return true end
    cancel(row.transfer) -- destination lost: the original keeps its work and its lines
    return false
end

function M.finish(dest)
    local copy = M.record(dest)
    local t = copy and copy.unpaid and copy.transfer
    if not t or t.dest ~= dest or not t.source or t.source.valid or not craft_matches(dest, t) then return false end
    -- The regular sweep may already have removed the invalid source row.
    local sites = storage.rsc_silo_under_construction
    for i = #sites, 1, -1 do
        local row = sites[i]
        if not row.unpaid and row.transfer and row.transfer.dest == dest then table.remove(sites, i); break end
    end
    copy.stage, copy.work_value, copy.final_building = t.stage, t.work_value, t.final_building
    copy.unpaid, copy.cloned_from, copy.transfer = nil, nil, nil
    dest.products_finished, dest.custom_status = t.finished, t.status
    dest.disabled_by_script, dest.minable_flag = t.disabled, t.minable
    return true
end

-- Explicit independent rebuild. Keep the clone and all its contents until its
-- owner opts in and unloads it; never invalidate the result inside clone_area.
function M.restart(dest, quality_for_site)
    local copy = M.record(dest)
    if not copy or not copy.unpaid or copy.transfer then return "not-available" end
    if dest.has_items_inside() or next(dest.get_fluid_contents()) then return "unload" end
    local name = first_stage(dest.name)
    if not name or not prototypes.entity[name] then return "not-available" end
    local surface = dest.surface
    local spec = {name = "entity-ghost", inner_name = name, position = dest.position, direction = dest.direction,
        force = dest.force, quality = quality_for_site(dest.quality), raise_built = true}
    if not dest.destroy({raise_destroy = true}) then return "not-available" end
    local ghost = surface.create_entity(spec)
    -- If another handler refuses the ghost, the player can still build a new site normally.
    return valid(ghost) and "ordered" or "place-kit"
end

return M
