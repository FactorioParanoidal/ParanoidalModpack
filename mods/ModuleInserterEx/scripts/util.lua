local types = require("scripts.types")
local paranoidal_debug = require("paranoidal-debug-chat")

local util = {}

util.inventory_defines_map = {
    ["furnace"] = defines.inventory.crafter_modules,
    ["assembling-machine"] = defines.inventory.crafter_modules,
    ["lab"] = defines.inventory.lab_modules,
    ["mining-drill"] = defines.inventory.mining_drill_modules,
    ["rocket-silo"] = defines.inventory.crafter_modules,
    ["beacon"] = defines.inventory.beacon_modules,
}

-- A name-only query uses the editor's maximum. A real device or ghost
-- has its own capacity, which can differ even within one prototype name.
function util.prototype_slots(proto, quality)
    local inventory = proto and util.inventory_defines_map[proto.type]
    if not inventory then return 0 end
    return proto.get_inventory_size(inventory, quality or "normal") or 0
end

function util.entity_slots(entity)
    if entity.type == "entity-ghost" then
        return util.prototype_slots(entity.ghost_prototype, entity.quality)
    end
    local inventory = entity.get_module_inventory()
    return inventory and #inventory or 0
end

--- @return string
function util.generate_random_name()
    local names = game.backer_names
    if #names == 0 then return "Module Inserter" end
    return names[math.random(1, #names)]
end

--- @param table table
--- @return boolean
function util.table_is_empty(table)
    return next(table) == nil
end

--- @param name string
--- @return string
function util.convert_entity_name(name)
    -- SE "grounded" entities use the same modules as the non-grounded form, so convert to use that here
    local check = name:match("^(se-.*)-grounded$")
    if check and prototypes.entity[check] then
        return check
    end
    return name
end

--- @param entity LuaEntity
--- @return string
function util.get_entity_name(entity)
    if entity.type == "entity-ghost" then
        return entity.ghost_name
    else
        return entity.name
    end
end

--- @param entity LuaEntity
--- @return string
function util.get_entity_type(entity)
    if entity.type == "entity-ghost" then
        return entity.ghost_type
    else
        return entity.type
    end
end

--- @param pair RecipeIDAndQualityIDPair?
--- @return PrototypeWithQuality?
function util.normalize_recipe_id_quality_pair(pair)
    if not pair then return nil end
    local string_pair = {}
    if type(pair.name) == "string" then
        string_pair.name = pair.name
    else
        string_pair.name = pair.name.name
    end
    if not pair.quality then
        string_pair.quality = "normal"
    elseif type(pair.quality) == "string" then
        string_pair.quality = pair.quality
    else
        string_pair.quality = pair.quality.name
    end
    return string_pair
end

--- @param entity LuaEntity?
--- @return PrototypeWithQuality?
function util.recipe_pair_from_entity(entity)
    if not entity or not entity.valid then return nil end

    local type = util.get_entity_type(entity)

    if type == "assembling-machine" or type == "rocket-silo" or type == "furnace" then
        local r, q = entity.get_recipe()
        if r then return {name = r.name, quality = q and q.name or "normal"} end
    end
    if type == "furnace" and entity.type ~= "entity-ghost" then
        return util.normalize_recipe_id_quality_pair(entity.previous_recipe)
    end
    return nil
end

--- @param entity string
--- @param module_config ModuleConfig
--- @return boolean, LocalisedString True if valid, else false and a localised error message
function util.entity_valid_for_modules(entity, module_config)
    local entity_proto = prototypes.entity[entity]
    if entity_proto.allowed_effects then
        for effect, module_name in pairs(module_config.effects) do
            if not entity_proto.allowed_effects[effect] then
                return false,
                    { "inventory-restriction.cant-insert-module", prototypes.item[module_name].localised_name,
                        entity_proto.localised_name }
            end
        end
    end
    if entity_proto.allowed_module_categories then
        for category, module_name in pairs(module_config.categories) do
            if not entity_proto.allowed_module_categories[category] then
                return false,
                    { "inventory-restriction.cant-insert-module", prototypes.item[module_name].localised_name,
                        entity_proto.localised_name }
            end
        end
    end
    return true
end

--- @param entity string
--- @param module_config_set ModuleConfigSet
--- @return boolean, LocalisedString True if valid, else false and a localised error message
function util.entity_valid_for_module_set(entity, module_config_set)
    for _, module_row in pairs(module_config_set.configs) do
        local valid, error = util.entity_valid_for_modules(entity, module_row)
        if not valid then
            return valid, error
        end
    end
    return true
end

--- @param module string
--- @param target_config TargetConfig
--- @return boolean, LocalisedString True if valid, else false and a localised error message
function util.module_valid_for_config(module, target_config, quality)
    local proto = prototypes.item[module]
    local itemEffects = proto.get_module_effects(quality or "normal")
    for _, entity in pairs(target_config.entities) do
        local entity_proto = prototypes.entity[entity]
        if entity_proto.allowed_module_categories and not entity_proto.allowed_module_categories[proto.category] then
            return false,
                { "inventory-restriction.cant-insert-module", proto.localised_name, entity_proto.localised_name }
        end
        if itemEffects then
            for name, effect in pairs(itemEffects) do
                if effect > 0 then
                    if entity_proto.allowed_effects and not entity_proto.allowed_effects[name] then
                        return false,
                            { "inventory-restriction.cant-insert-module", proto.localised_name, entity_proto
                                .localised_name }
                    end
                end
            end
        end
    end
    return true
end

--- @param module BlueprintItemIDAndQualityIDPair
--- @param stack_index int
--- @param inventory_define defines.inventory
--- @return BlueprintInsertPlan
local function createBlueprintInsertPlan(module, stack_index, inventory_define)
    --- @type BlueprintInsertPlan
    return {
        id = {name = module.name, quality = module.quality or "normal"},
        items = {
            in_inventory = { {
                inventory = inventory_define,
                stack = stack_index - 1,
                count = 1,
            } }
        }
    }
end

--- Removes plans in the provided array that have an inventory target matching the provided define
--- Allows removing module requests, while leaving requests for ingredients or other items
--- @param plans BlueprintInsertPlan[]
--- @param inventory_define defines.inventory
local function removePlansWithInventoryTarget(plans, inventory_define)
    for ip = #plans, 1, -1 do
        local items = plans[ip].items
        local in_inv = items.in_inventory
        if in_inv then
            for ii = #in_inv, 1, -1 do
                if in_inv[ii].inventory == inventory_define then
                    table.remove(in_inv, ii)
                end
            end
        end
        if (not in_inv or #in_inv == 0) and (items.grid_count or 0) == 0 then
            table.remove(plans, ip)
        end
    end
end

-- Ascending slots only: advance through the configuration's runs once. Empty runs and
-- runs with no module are distinct; a missing module still occupies its configured slots.
function util.modules_by_slot(config)
    local list, group, last, module = config.module_list, 0, 0, nil
    return function(slot)
        while slot > last do
            group = group + 1
            local entry = list[group]
            if not entry then last, module = math.huge, nil; break end
            last = last + entry.count
            module = entry.module
        end
        return module
    end
end

--- Process data to create logistic requests to insert/remove modules
--- @param entity LuaEntity -- Already checked to be valid
--- @param module_config ModuleConfig
--- @param clear boolean If true, remove all current modules
function util.create_request_proxy(entity, module_config, clear)
    if not (entity and entity.valid) or entity.type == "tile-ghost" then return end
    if entity.type == "entity-ghost" then
        local inventory_define = util.inventory_defines_map[entity.ghost_type]
        if not inventory_define then return end
        local slots = util.entity_slots(entity)
        if slots == 0 then return end
        local insert_plan = entity.insert_plan
        removePlansWithInventoryTarget(insert_plan, inventory_define)
        if #module_config.module_list > 0 then
            local module_at = util.modules_by_slot(module_config)
            for i = 1, slots do
                local insert_module = module_at(i)
                if insert_module then
                    table.insert(insert_plan, createBlueprintInsertPlan(insert_module, i, inventory_define))
                end
            end
        end
        entity.insert_plan = insert_plan
        return
    end

    local module_inventory = entity.get_module_inventory()
    if not module_inventory then
        return
    end

    local inventory_define = util.inventory_defines_map[entity.type]
    if not inventory_define then
        paranoidal_debug.print("Ошибка ModuleInserterEx: неизвестный тип инвентаря: " .. entity.type)
        if not paranoidal_debug.enabled() then
            entity.force.print({"miex-feedback.unsupported-machine", entity.localised_name})
        end
        return
    end

    -- Determine what module additions/removals are needed
    ---@type BlueprintInsertPlan[]
    local module_requests = {}
    ---@type BlueprintInsertPlan[]
    local new_removal_plan = {}
    -- Alt-selection cancels orders without altering installed modules.
    local slots = (clear or #module_config.module_list > 0) and #module_inventory or 0
    local module_at = slots > 0 and util.modules_by_slot(module_config)
    for i = 1, slots do
        local stack = module_inventory[i]
        local target = module_at(i)
        local need_to_remove = clear
        local need_to_add = not not target
        if stack.valid_for_read then
            -- If it's already the target module, then do nothing
            if target and stack.name == target.name and stack.quality.name == (target.quality or "normal") then
                need_to_add = false
                need_to_remove = false
            elseif need_to_add then
                need_to_remove = true
            end
        end

        if target and need_to_add then
            -- Plan arrays must be dense. The physical slot belongs in items.in_inventory.
            module_requests[#module_requests + 1] = createBlueprintInsertPlan(target, i, inventory_define)
        end
        if need_to_remove and stack.valid_for_read then
            new_removal_plan[#new_removal_plan + 1] = createBlueprintInsertPlan({ name = stack.name, quality = stack.quality.name }, i,
                inventory_define)
        end
    end

    local proxy = entity.item_request_proxy
    if proxy and proxy.valid then
        -- Capture both halves first. When changing from delivery to removal
        -- (or vice versa), don't briefly leave the proxy without any work.
        local insert_plan, removal_plan = proxy.insert_plan, proxy.removal_plan
        removePlansWithInventoryTarget(insert_plan, inventory_define)
        removePlansWithInventoryTarget(removal_plan, inventory_define)
        for _, plan in ipairs(module_requests) do insert_plan[#insert_plan + 1] = plan end
        for _, plan in ipairs(new_removal_plan) do removal_plan[#removal_plan + 1] = plan end
        if #insert_plan == 0 then
            proxy.removal_plan = removal_plan
            if proxy.valid then proxy.insert_plan = insert_plan end
        else
            proxy.insert_plan = insert_plan
            if proxy.valid then proxy.removal_plan = removal_plan end
        end
    elseif #module_requests > 0 or #new_removal_plan > 0 then
        -- Else make a new proxy with our requests/removals
        local create_info = {
            name = "item-request-proxy",
            position = entity.position,
            force = entity.force,
            target = entity,
            modules = module_requests,
            raise_built = true
        }
        if next(new_removal_plan) ~= nil then
            create_info.removal_plan = new_removal_plan
        end

        entity.surface.create_entity(create_info)
    end
end

--- @param entity_name string|PrototypeWithQuality?
--- @param fallback LocalisedString
--- @return LocalisedString
function util.get_localised_recipe_name(entity_name, fallback)
    local name = nil
    if type(entity_name) == "string" then
        name = entity_name
    elseif entity_name then
        name = entity_name.name
    end
    return name and prototypes.recipe[name] and prototypes.recipe[name].localised_name or fallback
end

--- @param target_config TargetConfig
--- @return boolean
function util.target_config_has_entries(target_config)
    return not util.table_is_empty(target_config.entities) or
        not util.table_is_empty(target_config.recipes) or
        (target_config.slot_count ~= nil)
end

--- @param target_config TargetConfig
--- @return int
function util.get_target_config_max_slots(target_config)
    if target_config.slot_count then return target_config.slot_count end
    if #target_config.recipes > 0 and #target_config.entities == 0 then
        return storage.max_slot_count
    end
    local max_slots = 0
    for _, target in pairs(target_config.entities) do
        max_slots = math.max(max_slots, storage.name_to_slot_count[target] or 0)
    end
    return max_slots
end

--- Resize the module lists if needed
--- @param a BlueprintItemIDAndQualityIDPair?
--- @param b BlueprintItemIDAndQualityIDPair?
function util.check_bp_pairs_equal(a, b)
    if not a and not b then
        return true
    end
    if not a or not b then
        return false
    end
    return a.name == b.name and (a.quality or "normal") == (b.quality or "normal")
end

--- Resize the module lists if needed
--- @param slots int Max number of slots in each row
--- @param module_config ModuleConfig
function util.normalize_module_config(slots, module_config)
    local sum = 0
    local module_list = module_config.module_list
    -- First scan and remove any extra definitions beyond the max slot count
    for i = 1, #module_list do
        local entry = module_list[i]
        sum = sum + entry.count
        if sum >= slots then
            entry.count = entry.count - (sum - slots)
            local offset = (entry.count < 1) and 0 or 1
            for x = i + offset, #module_list do
                module_list[x] = nil
            end
            break
        end
    end
    -- Next, scan in reverse order and merge entrys than can be merged
    for i = #module_list, 1, -1 do
        local entry = module_list[i]
        if entry.count == 0 then
            table.remove(module_list, i)
        elseif i > 1 then
            local prev_entry = module_list[i - 1]
            if util.check_bp_pairs_equal(entry.module, prev_entry.module) then
                prev_entry.count = prev_entry.count + entry.count
                table.remove(module_list, i)
            end
        end
    end

    -- Ensure an empty group at the end to fill out the slot count
    if sum < slots then
        if #module_list > 0 and not module_list[#module_list].module then
            module_list[#module_list].count = module_list[#module_list].count + slots - sum
        else
            local new_entry = types.make_module_config_entry()
            new_entry.count = slots - sum
            table.insert(module_list, new_entry)
        end
    end

    -- Rebuild category/effect mapping
    module_config.categories = {}
    module_config.effects = {}
    for _, module_entry in pairs(module_config.module_list) do
        if module_entry and module_entry.module then
            local name = module_entry.module.name
            ---@cast name string
            local module_proto = prototypes.item[name]
            if module_proto and module_proto.type == "module" then
                local quality = module_entry.module.quality or "normal"
                module_config.categories[module_proto.category] = name
                for cat, val in pairs(module_proto.get_module_effects(quality) or {}) do
                    if val > 0 then
                        module_config.effects[cat] = name
                    end
                end
            end
        end
    end
end

--- Resize the module lists if needed
--- @param slots int Number of slots in each row
--- @param module_set ModuleConfigSet
function util.normalize_module_set(slots, module_set)
    if not module_set.configs[1] then module_set.configs[1] = types.make_module_config() end
    local index = 1
    while index <= #module_set.configs do
        util.normalize_module_config(slots, module_set.configs[index])
        index = index + 1
    end
end

--- Resize the config set, removing empty slots
--- @param target_config TargetConfig
function util.normalize_target_config(target_config)
    -- Remove all empty configs
    local index = 1
    while index <= #target_config.entities do
        local have_entries = target_config.entities[index] ~= nil
        if not have_entries then
            table.remove(target_config.entities, index)
        else
            index = index + 1
        end
    end

    -- ensure there is a recipe array
    target_config.recipes = target_config.recipes or {}

    -- ensure there is a show_details field
    target_config.show_details = target_config.show_details or false

    -- slot_count can be null to indicate it is not used
end

--- Resize the config rows, removing empty rows, and making sure one empty row at the end
--- @param config PresetConfig
function util.normalize_preset_config(config)
    util.normalize_module_set(storage.max_slot_count, config.default)
    -- Remove all empty configs
    local index = 1
    while index <= #config.rows do
        local row_config = config.rows[index]
        util.normalize_target_config(row_config.target)
        local have_entries = util.target_config_has_entries(row_config.target)
        if not have_entries then
            if not row_config.target.show_details then
                table.remove(config.rows, index)
            else
                index = index + 1
            end
        else
            util.normalize_module_set(util.get_target_config_max_slots(row_config.target), row_config.module_configs)
            index = index + 1
        end
    end

    -- Ensure a single empty config to the end
    if #config.rows == 0 or util.target_config_has_entries(config.rows[#config.rows].target) then
        table.insert(config.rows, types.make_row_config())
    end
end

--- @param module_config ModuleConfig The config to update
--- @param slot int machine slot to update
--- @param module BlueprintItemIDAndQualityIDPair? module to set in this slot, nil for none
function util.set_module_slot(module_config, slot, module)
    local sum = 0
    local module_list = module_config.module_list
    local list_index = 0
    for i = 1, #module_list do
        sum = sum + module_list[i].count
        if sum >= slot then
            list_index = i
            break
        end
    end

    if sum < (slot - 1) then
        -- Need a "spacer" of empty module slots
        local new_entry = types.make_module_config_entry()
        new_entry.count = slot - sum - 1
        table.insert(module_list, new_entry)
    end
    if sum < slot then
        -- Need a new entry
        local new_entry = types.make_module_config_entry()
        new_entry.count = 1
        new_entry.module = module
        table.insert(module_list, new_entry)
    else
        -- Need to edit an existing entry
        local old_entry = module_list[list_index]
        if old_entry.module == module then return end -- Already set to what we want
        if old_entry.count == 1 then
            -- Just need to update the existing one
            old_entry.module = module
            return
        end
        -- Else, need to shrink or split the existing one, and add a new one
        local start_index = sum - old_entry.count + 1
        local end_index = sum

        local new_entry = types.make_module_config_entry()
        new_entry.count = 1
        new_entry.module = module
        if start_index == slot then
            old_entry.count = old_entry.count - 1
            table.insert(module_list, list_index, new_entry)
        elseif end_index == slot then
            old_entry.count = old_entry.count - 1
            table.insert(module_list, list_index + 1, new_entry)
        else
            old_entry.count = slot - start_index
            table.insert(module_list, list_index + 1, new_entry)
            local split_entry = types.make_module_config_entry()
            split_entry.count = end_index - slot
            split_entry.module = old_entry.module
            table.insert(module_list, list_index + 2, split_entry)
        end
    end
end

--- @param module_config ModuleConfig The config to get from
--- @param slot int machine slot to update
--- @return BlueprintItemIDAndQualityIDPair? module set in this slot, nil for none
function util.get_module_for_slot(module_config, slot)
    -- TODO would likely be more efficient to not use this function...
    local sum = 0
    local module_list = module_config.module_list
    for i = 1, #module_list do
        sum = sum + module_list[i].count
        if sum >= slot then
            return module_list[i].module
        end
    end
    return nil
end

--- @param recipe LuaRecipePrototype
--- @param modules ModuleConfig
--- @return true|false, LocalisedString
function util.modules_allowed(recipe, modules)
    if recipe.allowed_effects then
        for effect, _ in pairs(modules.effects) do
            if not recipe.allowed_effects[effect] then
                return false, { "item-limitation." .. effect .. "-effect" }
            end
        end
    end
    if recipe.allowed_module_categories then
        for category, _ in pairs(modules.categories) do
            if not recipe.allowed_module_categories[category] then
                return false, { "item-limitation." .. category .. "-effect" }
            end
        end
    end
    return true
end

function util.array_contains(tab, search_for)
    for _, value in ipairs(tab) do
        if value == search_for then
            return true
        end
    end

    return false
end

--- @param tab PrototypeWithQuality[]
--- @param recipe PrototypeWithQuality
function util.array_contains_recipe(tab, recipe, ignore_index)
    for index, value in ipairs(tab) do
        if index ~= ignore_index and value.name == recipe.name and
            (not value.quality or value.quality == "normal" or value.quality == recipe.quality) then
            return true
        end
    end

    return false
end

--- @param entity_name string
--- @param recipe PrototypeWithQuality?
--- @param target TargetConfig
--- @return boolean True if the entity/recipe matches the given target config
function util.target_config_matches_entity(entity_name, recipe, target, slots)
    if not target.slot_count and #target.entities == 0 and #target.recipes == 0 then
        return false
    end
    if target.slot_count and target.slot_count ~= (slots or storage.name_to_slot_count[entity_name]) then
        -- Using slot count, and candidate has a different number of slots
        return false
    end
    if #target.entities ~= 0 and not util.array_contains(target.entities, entity_name) then
        -- Entitie(s) have been selected, and the candidate is not one of them
        return false
    end
    if #target.recipes ~= 0 then
        -- Recipe(s) have been selected, and the candidate is not one of them (or has no recipe set)
        if not recipe or not util.array_contains_recipe(target.recipes, recipe) then
            return false
        end
    end
    return true
end

--- @param entity_name string
--- @param recipe PrototypeWithQuality?
--- @param preset PresetConfig
--- @return ModuleConfigSet|true Module config set to use for this entity, or true if none
function util.find_module_set_to_use_for_entity(entity_name, recipe, preset, slots)
    -- The first matching row wins, including slot-only conditions.
    for _, row in ipairs(preset.rows) do
        if util.target_config_matches_entity(entity_name, recipe, row.target, slots) then
            return row.module_configs
        end
    end
    -- Otherwise, use default if enabled
    if preset.use_default then
        return preset.default
    end
    return true
end

--- @param name string
--- @param recipe PrototypeWithQuality?
--- @param module_config_set ModuleConfigSet
--- @return ModuleConfig|false, {[LocalisedString]: LocalisedString}? Module config to use for this entity, or false if none, with table of error messages
function util.choose_module_config_from_set(name, recipe, module_config_set, slots)
    --- @type ModuleConfig?
    local config_to_use = nil
    local messages = {}
    for _, configured in ipairs(module_config_set.configs) do
        local module_config = configured
        if slots then
            -- Ignore prohibited effects in slots the target does not have.
            -- Never truncate the shared preset; cache the prefix per capacity.
            local used = 0
            for _, run in ipairs(configured.module_list) do
                used = used + run.count
                if used > slots then
                    module_config = types.make_module_config()
                    for i, entry in ipairs(configured.module_list) do
                        module_config.module_list[i] = {module = entry.module, count = entry.count}
                    end
                    util.normalize_module_config(slots, module_config)
                    break
                end
            end
        end
        local valid, message = util.entity_valid_for_modules(name, module_config)
        if valid then
            if recipe then
                valid, message = util.modules_allowed(prototypes.recipe[recipe.name], module_config)
                if valid then
                    config_to_use = module_config
                    break
                else
                    messages[message] = message ---@diagnostic disable-line: need-check-nil
                end
            else
                config_to_use = module_config
                break
            end
        else
            messages[message] = message ---@diagnostic disable-line: need-check-nil
        end
    end
    if config_to_use then
        return config_to_use
    else
        return false, messages
    end
end

return util
