-- Each base owns its helpers. Legacy storage[tab][unit] rows remain the source
-- of truth; reverse links only locate a row and must agree with the object in it.
local M = {compounds={}, names={}, hidden_names={}}
local compounds = M.compounds
local keys, hidden_names, tables = {}, {}, {}
for key in pairs(BioInd.HE_map) do keys[#keys+1] = key end
table.sort(keys)
local function overlay(name, spec) return spec.new_base_name and spec.new_base_name ~= name end
for name, data in pairs(BioInd.compound_entities) do
    if data.base and prototypes.entity[data.base.name] then
        local spec = table.deepcopy(data)
        for key, part in pairs(spec.hidden) do
            if not (part.name and prototypes.entity[part.name]) then spec.hidden[key] = nil
            elseif not hidden_names[part.name] then
                hidden_names[part.name] = true
                M.hidden_names[#M.hidden_names+1] = part.name
            end
        end
        compounds[name] = spec
        tables[spec.tab] = true
        M.names[#M.names+1] = name
    end
end
table.sort(M.names)
table.sort(M.hidden_names)
local arboretum = compounds['bi-arboretum']
M.arboretum_radar = arboretum and arboretum.hidden.radar and arboretum.hidden.radar.name
local garden = compounds['bi-bio-garden']
local garden_pole = garden and garden.hidden.pole and garden.hidden.pole.name
local farm_panel = 'bi-bio-farm-hidden-panel'

local garden_connectors
function M.get_garden_connectors()
    if garden_connectors then return garden_connectors end
    garden_connectors = {}
    if garden_pole then
        for name in pairs(prototypes.get_entity_filtered{{filter='type', type='electric-pole'}}) do
            if name ~= garden_pole and name ~= 'bi-musk-mat-hidden-pole' then
                garden_connectors[#garden_connectors+1] = name
            end
        end
    end
    return garden_connectors
end

local function connect_garden(pole)
    local copper = defines.wire_connector_id.pole_copper
    local own = pole.get_wire_connector(copper, true)
    if not own then return end
    own.disconnect_all()
    local reach = pole.prototype.get_max_wire_distance(pole.quality)
    -- Prioritize neighbouring gardens. Do not join the grids of another force.
    for _, names in ipairs({{garden_pole}, M.get_garden_connectors()}) do
        if names[1] then
            for _, other in pairs(pole.surface.find_entities_filtered{position=pole.position,
                radius=reach, type='electric-pole', force=pole.force, name=names}) do
                if other ~= pole then
                    local target = other.get_wire_connector(copper, true)
                    if target then own.connect_to(target, false) end
                end
            end
        end
    end
end

local function position(base, part)
    local p, offset = base.position, part.base_offset
    if offset then return {x=p.x+(offset.x or offset[1]), y=p.y+(offset.y or offset[2])} end
    return p
end

local function active(row)
    return row and row.base and row.base.valid and storage[row.owner_tab] and storage[row.owner_tab][row.owner_id] == row
end

local function watch(row, id, tab)
    row.owner_id, row.owner_tab = id, tab
    row.base_registration = script.register_on_object_destroyed(row.base)
    storage.bi_compound_watch[row.base_registration] = row
    row.part_ids = row.part_ids or {}
end

local function unbind(row, key)
    local id = row.part_ids and row.part_ids[key]
    local object = row[key]
    if id then
        if storage.bi_part_owners[id] == row then storage.bi_part_owners[id] = nil end
        if key == 'radar' then
            local map = storage.bi_arboretum_radar_table
            if map and map[id] == row.owner_id then map[id] = nil end
        end
        row.part_ids[key] = nil
    end
    row[key] = nil
    return object
end

local function bind(row, key, entity)
    local id = entity.unit_number
    row[key], row.part_ids[key] = entity, id
    storage.bi_part_owners[id] = row
    entity.minable_flag, entity.destructible = false, false
    if key == 'radar' and entity.name == M.arboretum_radar then
        local map = storage.bi_arboretum_radar_table or {}
        storage.bi_arboretum_radar_table = map
        map[id] = row.owner_id
        entity.backer_name = ''
    end
end

local function rebuild_links()
    storage.bi_compound_watch, storage.bi_part_owners = {}, {}
    if arboretum then storage.bi_arboretum_radar_table = {} end
    for tab in pairs(tables) do
        for id, row in pairs(storage[tab] or {}) do
            row.part_ids, row.owner_id, row.owner_tab, row.base_registration = {}, id, tab, nil
            local base = row.base
            local spec = base and base.valid and compounds[base.name]
            if spec and spec.tab == tab and base.unit_number == id and not overlay(base.name, spec) then
                watch(row, id, tab)
                for _, key in ipairs(keys) do
                    local object, part = row[key], spec.hidden[key]
                    if object and object.valid and part and object.name == part.name and not storage.bi_part_owners[object.unit_number] then
                        bind(row, key, object)
                    elseif object and not object.valid then row[key] = nil end
                end
            end
        end
    end
end

local function ensure_links()
    if not storage.bi_compound_watch or not storage.bi_part_owners then rebuild_links() end
end

local function destroy(object)
    if object and object.valid then object.destroy{raise_destroy=true} end
end

local function retire(row)
    local tab = row.owner_tab and storage[row.owner_tab]
    if tab and tab[row.owner_id] == row then tab[row.owner_id] = nil end
    if row.base_registration then storage.bi_compound_watch[row.base_registration] = nil end
    for _, key in ipairs(keys) do
        local object = unbind(row, key)
        if object and object.valid and not storage.bi_part_owners[object.unit_number] then destroy(object) end
    end
end

-- Lookup by centre: some helpers have no collision box. A live neighbour is
-- never a donor. A same-tick fast replacement can claim an orphan before the
-- old base's delayed destruction notification arrives.
local function adopt(row, part)
    local base = row.base
    local best
    for _, object in ipairs(base.surface.find_entities_filtered{name=part.name, force=base.force,
        position=position(base, part), radius=0.01}) do
        if object.valid then
            local owner = storage.bi_part_owners[object.unit_number]
            if not active(owner) then
                if owner then
                    for _, key in ipairs(keys) do if owner[key] == object then unbind(owner, key); break end end
                end
                if not best then best = object
                elseif part.name == farm_panel and best.quality ~= base.quality and object.quality == base.quality then
                    destroy(best)
                    best = object
                else destroy(object) end
                if not active(row) then return end
            end
        end
    end
    return best
end

local function create(row, key, part, previous)
    local base = row.base
    local target = base.surface.create_entity{name=part.name, position=position(base, part), force=base.force,
        quality=part.name == farm_panel and base.quality or nil}
    if not (target and target.valid) then return end
    if part.name == farm_panel and target.quality ~= base.quality then target.destroy(); return end
    if previous then
        if not previous.destroy{raise_destroy=true} then target.destroy(); return end
        if row[key] == previous then unbind(row, key) end
    end
    if not target.valid then return end
    if not active(row) or (row[key] and row[key].valid) then target.destroy(); return end
    bind(row, key, target)
    if key == 'pole' and target.name == garden_pole then connect_garden(target) end
    -- Preserve the extra base_entity argument; observers may synchronously
    -- destroy either side, so publish only after ownership is visible.
    script.raise_event(defines.events.script_raised_built, {entity=target, base_entity=base})
    if not active(row) then
        if target.valid and storage.bi_part_owners[target.unit_number] == row then unbind(row, key); destroy(target) end
        return
    end
    if target.valid and row[key] == target then return target end
    if row[key] == target then unbind(row, key) end
end

local function relocate(row, key, object, part)
    local base = row.base
    if object.surface ~= base.surface then return false end
    local old, target = object.position, position(base, part)
    if old.x ~= target.x or old.y ~= target.y then
        if not object.teleport(target, nil, false, false) then return false end
        if key == 'pole' and object.name == garden_pole then connect_garden(object) end
        script.raise_script_teleported{entity=object, old_position=old, old_surface_index=base.surface_index}
    end
    return active(row) and object.valid and row[key] == object
end

function M.register(base, reuse)
    if not (base and base.valid) then return nil, 0, 0, 0 end
    local spec = compounds[base.name]
    if not spec or overlay(base.name, spec) then return nil, 0, 0, 0 end
    ensure_links()
    local tab = storage[spec.tab] or {}
    storage[spec.tab] = tab
    local id = base.unit_number
    local row = tab[id]
    if not row then row = {base=base}; tab[id] = row end
    if not row.base_registration then watch(row, id, spec.tab) end
    local created, adopted, missing = 0, 0, 0
    for _, key in ipairs(keys) do
        if not active(row) then break end
        local part, object = spec.hidden[key], row[key]
        if object and not object.valid then unbind(row, key); object = nil end
        if object and (not part or object.name ~= part.name or storage.bi_part_owners[object.unit_number] ~= row) then
            unbind(row, key)
            if not storage.bi_part_owners[object.unit_number] then destroy(object) end
            object = nil
        end
        if part and active(row) then
            local found = false
            if not object and reuse then
                object = adopt(row, part)
                if not active(row) then break end
                if object and object.valid then
                    bind(row, key, object)
                    found = true
                    if key == 'pole' and object.name == garden_pole then connect_garden(object) end
                else object = nil end
            end
            if object and object.force ~= base.force then object.force = base.force end
            if object and not relocate(row, key, object, part) then
                if not active(row) then break end
                if object.valid then missing = missing+1 else unbind(row, key); object = nil end
            end
            if not object or (part.name == farm_panel and object.quality ~= base.quality) then
                if create(row, key, part, object) then created = created+1 else missing = missing+1 end
            elseif found then adopted = adopted+1 end
        end
    end
    for key, value in pairs(spec.optional or {}) do if row[key] == nil then row[key] = value end end
    return row, created, adopted, missing
end

function M.built(entity)
    local spec = compounds[entity.name]
    if not spec then return end
    if not overlay(entity.name, spec) then return M.register(entity, true) end
    if not compounds[spec.new_base_name] then return end
    local health = entity.health
    local base = entity.surface.create_entity{name=spec.new_base_name, position=entity.position,
        direction=entity.direction, force=entity.force, quality=entity.quality}
    if not (base and base.valid) then return end
    if health then base.health = math.min(health, base.max_health) end
    if not entity.destroy{raise_destroy=true} then
        if base.valid then base.destroy() end
        return
    end
    if base.valid then script.raise_script_built{entity=base} end
end

function M.removed(entity)
    ensure_links()
    local tab = storage[compounds[entity.name].tab]
    local row = tab and tab[entity.unit_number]
    if row and row.base == entity then retire(row) end
end

function M.destroyed(event)
    local watch = storage.bi_compound_watch
    local row = watch and watch[event.registration_number]
    if row and not (row.base and row.base.valid) then retire(row) end
end

function M.surface_removed()
    ensure_links()
    for tab in pairs(tables) do
        for _, row in pairs(storage[tab] or {}) do if not active(row) then retire(row) end end
    end
end

function M.moved(event)
    local base = event.entity
    if base and base.valid then M.register(base, true) end
end

-- Area cloning can produce a base before or after its wired helpers. Reconcile
-- the batch on the next tick rather than immediately generating a second set.
local function finish_clones()
    local pending = storage.bi_pending_clones
    storage.bi_pending_clones = nil
    script.on_nth_tick(1, nil)
    if not pending then return end
    ensure_links()
    for _, base in ipairs(pending.bases) do if base.valid then M.built(base) end end
    for _, helper in ipairs(pending.parts) do
        if helper.valid and not active(storage.bi_part_owners[helper.unit_number]) then destroy(helper) end
    end
end

function M.resume_clones()
    if storage.bi_pending_clones then script.on_nth_tick(1, finish_clones) end
end

function M.cloned(event)
    local object = event.destination
    if not (object and object.valid) then return end
    local name = object.name
    if not (compounds[name] or hidden_names[name]) then return end
    if not storage.bi_pending_clones then
        storage.bi_pending_clones = {bases={}, parts={}}
        M.resume_clones()
    end
    local pending = storage.bi_pending_clones
    local list = compounds[name] and pending.bases or pending.parts
    list[#list+1] = object
end

function M.damaged(event)
    local entity = event.entity
    if not (entity and entity.valid) or event.final_damage_amount == 0 or event.final_health <= 0 then return end
    local tab = storage.bi_arboretum_table
    if not tab then return end
    local base = entity.name == 'bi-arboretum'
    local map = storage.bi_arboretum_radar_table
    local id = base and entity.unit_number or (map and map[entity.unit_number])
    local row = id and tab[id]
    if not row or (not base and row.radar ~= entity) then return end
    local associated = base and row.radar or (not base and row.base)
    if associated and associated.valid then associated.health = event.final_health / entity.max_health * associated.max_health end
end

function M.setup_storage()
    local stats = {removed=0, restored=0, created=0, adopted=0, missing=0, registered={}}
    local used, names = {}, {}
    for _, name in ipairs(M.names) do
        local spec = compounds[name]
        if not overlay(name, spec) then names[#names+1] = name end
        used[spec.tab] = true
        storage[spec.tab] = storage[spec.tab] or {}
        for _, tab in ipairs(spec.add_global_tables or {}) do used[tab] = true; storage[tab] = storage[tab] or {} end
        for key, value in pairs(spec.add_global_values or {}) do
            used[key] = true
            if storage[key] == nil then storage[key] = value end
        end
    end
    for _, spec in pairs(BioInd.compound_entities) do
        if spec.tab and not used[spec.tab] then storage[spec.tab] = nil end
        for _, tab in ipairs(spec.add_global_tables or {}) do if not used[tab] then storage[tab] = nil end end
        for key in pairs(spec.add_global_values or {}) do if not used[key] then storage[key] = nil end end
    end
    rebuild_links()
    local function register(base, existing)
        local _, created, adopted, missing = M.register(base, true)
        stats.created, stats.adopted, stats.missing = stats.created+created, stats.adopted+adopted, stats.missing+missing
        if existing then stats.restored = stats.restored+created+adopted end
    end
    for tab in pairs(tables) do
        for _, row in pairs(storage[tab]) do
            if not row.base_registration or not active(row) then retire(row); stats.removed = stats.removed+1
            else register(row.base, true) end
        end
    end
    if names[1] then
        for _, surface in pairs(game.surfaces) do
            for _, base in pairs(surface.find_entities_filtered{name=names}) do
                if base.valid then
                    local name = base.name
                    if not storage[compounds[name].tab][base.unit_number] then
                        register(base, false)
                        stats.registered[name] = (stats.registered[name] or 0)+1
                    end
                end
            end
        end
    end
    return stats
end

return M
