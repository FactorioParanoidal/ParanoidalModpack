local EntitySwap = {}
local name_suffix_grounded = "-grounded"

-- Copy through one scratch slot so a failed spill can cancel the replacement
-- without losing the items already accepted by the provisional clone.
local function copy_inventory_items(entity, source, destination, scratch)
    for i = 1, #source do
        local original = source[i]
        if original.valid_for_read then
            if not scratch.set_stack(original) then return false end
            if destination then
                if i <= #destination then destination[i].transfer_stack(scratch) end
                if scratch.valid_for_read then destination.transfer_from_stack(scratch) end
            end
            if scratch.valid_for_read then
                local remaining = scratch.count
                local ground = entity.surface.spill_item_stack {
                    position = entity.position, stack = scratch, enable_looted = true,
                    force = entity.force, allow_belts = false,
                    drop_full_stack = true, use_start_position_on_failure = true,
                }
                local spilled = 0
                for _, item in ipairs(ground) do
                    if item.valid and item.stack.valid_for_read then spilled = spilled + item.stack.count end
                end
                if spilled > 0 then original.count = original.count - spilled end
                if spilled ~= remaining then return false end
            end
        end
    end
    return true
end

---@param entity LuaEntity
---@param prototype_name string
---@return LuaEntity?
function EntitySwap.swap_structure(entity, prototype_name)
    if storage.remove_placement_restrictions then return end
    local surface = entity.surface
    local recipe
    if entity.type == "assembling-machine" then
        recipe = entity.get_recipe()
    end
    local clone = surface.create_entity {
        name = prototype_name,
        position = entity.position,
        force = entity.force,
        direction = entity.direction,
        recipe = recipe and recipe.name,
        quality = entity.quality,
    }
    if not (clone and clone.valid) then return end
    local crafting_progress = recipe and entity.crafting_progress
    clone.operable = entity.operable
    clone.disabled_by_script = not entity.active -- Factorio 2.1: LuaEntity::active is read-only (2.0 wrote disabled_by_script)
    clone.destructible = entity.destructible
    clone.rotatable = entity.rotatable
    local inventories = {}
    for _, inv_type in pairs {
        defines.inventory.fuel,
        defines.inventory.burnt_result,
        defines.inventory.crafter_input,
        defines.inventory.crafter_output,
        defines.inventory.crafter_modules,
        defines.inventory.crafter_input,
        defines.inventory.crafter_output,
        defines.inventory.crafter_modules
    } do
        inventories[inv_type] = inv_type -- no duplicate indexes
    end
    local scratch = game.create_inventory(1)
    local checked = {}
    for _, inv_type in pairs(inventories) do
        local inv_a = entity.get_inventory(inv_type)
        if inv_a and not checked[inv_a.index or inv_type] then
            checked[inv_a.index or inv_type] = inv_a
            if not copy_inventory_items(entity, inv_a, clone.get_inventory(inv_type), scratch[1]) then
                scratch.destroy()
                clone.destroy()
                log("Factorissimo: could not safely move grounded inventory; kept the original entity")
                return
            end
        end
    end
    scratch.destroy()
    if crafting_progress then entity.crafting_progress = 0 end
    for _, inv in pairs(checked) do inv.clear() end
    -- Factorio 2.1: LuaEntity::fluidbox was removed, fluids are read and written on the entity
    for i = 1, math.min(entity.fluids_count, clone.fluids_count) do
        local fluid = entity.get_fluid(i)
        if fluid then clone.set_fluid(i, fluid) else clone.clear_fluid(i) end
    end
    if crafting_progress then
        clone.crafting_progress = crafting_progress
    end
    local proxy = surface.find_entity("item-request-proxy", entity.position)
    if proxy and next(proxy.item_requests) then
        surface.create_entity {
            name = "item-request-proxy",
            position = entity.position,
            force = entity.force,
            target = clone,
            --modules = util.deep_copy(proxy.item_requests)
            modules = util.deep_copy(proxy.insert_plan),
            removal_plan = util.deep_copy(proxy.removal_plan)
        }
    end
    entity.destroy()
    clone.teleport(clone.position) -- reconnect pipes
    return clone
end

local banned_entities = table.invert {
    "container",
    "logistic-container",
    "infinity-container",
    "linked-container",
    "proxy-container",
    "storage-tank",
    "cargo-wagon",
    "locomotive",
    "fluid-wagon",
    "artillery-wagon",
    "car",
    "spider-vehicle"
}

-- Without Space Exploration there is no spaceship floor: nothing to listen to.
if not script.active_mods["space-exploration"] then return end

factorissimo.on_event(factorissimo.events.on_built(), function(event)
    local entity = event.entity
    if not entity.valid or has_layout(entity.name) then return end

    local surface = entity.surface
    if surface.name ~= "se-spaceship-factory-floor" then
        return
    end

    local entity_type = entity.type == "entity-ghost" and entity.ghost_type or entity.type
    if banned_entities[entity_type] then
        factorissimo.cancel_creation(entity, event.player_index, {"factory-connection-text.se-cannot-build-in-spaceship-factory-building"}, nil, event.robot)
        return
    end

    local grounded_name = entity.name .. name_suffix_grounded
    if not prototypes.entity[grounded_name] then return end
    -- replace with grounded
    EntitySwap.swap_structure(entity, grounded_name)
end)
