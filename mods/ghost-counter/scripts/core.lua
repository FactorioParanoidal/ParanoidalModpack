local Requests = require("scripts.requests")
local product_amount = require("util").product_amount

---Gets or makes playerdata table.
---@param player_index uint LuaPlayer index
---@return Playerdata playerdata
function get_make_playerdata(player_index)
    local playerdata = storage.playerdata[player_index]

    if not playerdata then
        playerdata = {
            luaplayer=game.players[player_index],
            index=player_index,
            is_active=false,
            job={
                area={},
                ghosts={},
                requests={},
                requests_sorted={}
            },
            logistic_requests={},
            gui={},
            options={}
        }
        storage.playerdata[player_index] = playerdata
    end

    return playerdata
end

---Blueprints with omitted quality use normal, not the first quality of the lowest level.
function get_base_quality()
    return "normal"
end

---Returns GC Requests logistic section for a given player
---@param player_index uint Player index
---@return string
function get_logistic_section_name(player_index)
    return "Ghost Counter Requests [" .. player_index .. "]"
end

---Returns an empty request table for the given item.
---@param name string Item name
---@param quality string Quality name of item
---@return Request request
function make_empty_request(name, quality)
    return {name=name, quality=quality, count=0, inventory=0, requested=0}
end

---Sorts a table of `Request` objects by count, in descending order.
---@param requests table<string, Request> Table of requests to be sorted
---@return Request[] requests_sorted
function sort_requests(requests)
    local requests_sorted = {}
    for _, request in pairs(requests) do table.insert(requests_sorted, request) end

    table.sort(requests_sorted, function(a, b)
        if a.count > b.count then
            return true
        elseif a.count < b.count then
            return false
        elseif a.name < b.name then
            return true
        else
            return false
        end
    end)

    return requests_sorted
end

---Iterates over passed entities and counts items needed to build all ghost entities and tiles.
---@param entities LuaEntity[] table of entities
---@param ignore_tiles boolean Determines whether ghost tiles are counted
---@return table<uint, LuaEntity> ghosts table of actual ghost entities/tiles
---@return table requests table of requests, indexed by request name
function get_selection_counts(entities, ignore_tiles)
    local ghosts, requests = {}, {}
    local cache = {}

    -- Iterate over entities and filter out anything that's not a ghost
    local insert = table.insert
    for _, entity in pairs(entities) do
        local entity_type = entity.type
        if entity_type == "entity-ghost" or (entity_type == "tile-ghost" and not ignore_tiles) then
            local ghost_name = entity.ghost_name
            local quality = entity.quality.name
            local unit_number = entity.unit_number --[[@as uint]]

            -- Get item to place entity, from prototype if necessary
            if not cache[ghost_name] then
                local prototype = entity_type == "entity-ghost" and
                                    prototypes.entity[ghost_name] or
                                    prototypes.tile[ghost_name]
                cache[ghost_name] = {
                    item = prototype.items_to_place_this and prototype.items_to_place_this[1] or nil
                }
            end

            ghosts[unit_number] = {}

            -- If entity is associated with item, increment request for that item by `item.count`
            local item = cache[ghost_name].item

            if item then
                ---@cast item ItemStackDefinition
                local name_and_quality = item.name .. "+" .. quality

                requests[name_and_quality] = requests[name_and_quality] or make_empty_request(item.name, quality)
                requests[name_and_quality].count = requests[name_and_quality].count + item.count
                insert(ghosts[unit_number], {name=item.name, quality=quality, count=item.count})
            end

            -- If entity has module requests, increment request for each module type
            local item_requests = entity_type == "entity-ghost" and entity.item_requests or nil
            if item_requests and next(item_requests) then
                for _, item_request in pairs(item_requests) do
                    local item_request_quality = item_request.quality --[[@as string]]
                    local name_and_quality = item_request.name .. "+" .. item_request_quality

                    requests[name_and_quality] =
                        requests[name_and_quality] or make_empty_request(item_request.name, item_request_quality)
                    requests[name_and_quality].count = requests[name_and_quality].count + item_request.count

                    insert(ghosts[unit_number], {name=item_request.name, quality=item_request_quality, count=item_request.count})
                end
            end

            script.register_on_object_destroyed(entity)
        elseif entity_type == "item-request-proxy" then
            local unit_number = entity.unit_number --[[@as uint]]

            ghosts[unit_number] = {}

            for _, item_request in pairs(entity.item_requests) do
                local item_request_quality = item_request.quality --[[@as string]]
                local name_and_quality = item_request.name .. "+" .. item_request_quality

                requests[name_and_quality] =
                    requests[name_and_quality] or make_empty_request(item_request.name, item_request_quality)
                requests[name_and_quality].count = requests[name_and_quality].count + item_request.count

                insert(ghosts[unit_number], {name=item_request.name, quality=item_request_quality, count=item_request.count})
            end
            script.register_on_object_destroyed(entity)
        elseif entity.to_be_upgraded() then
            local unit_number = entity.unit_number --[[@as uint]]
            local prototype, target_quality = entity.get_upgrade_target()
            if not (prototype and target_quality and unit_number) then goto continue end
            local quality = target_quality.name
            local ghost_name = prototype.name

            -- Get item to place entity, from prototype if necessary
            if not cache[ghost_name] then
                cache[ghost_name] = {
                    item=prototype.items_to_place_this and prototype.items_to_place_this[1] or nil
                }
            end

            ghosts[unit_number] = {}

            -- If entity is associated with item, increment request for that item by `item.count`
            local item = cache[ghost_name].item
            if item then
                local name_and_quality = item.name .. "+" .. quality

                requests[name_and_quality] = requests[name_and_quality] or make_empty_request(item.name, quality)
                requests[name_and_quality].count = requests[name_and_quality].count + item.count

                insert(ghosts[unit_number], {name=item.name, quality=quality, count= item.count})
            end

            script.register_on_object_destroyed(entity)
        end
        ::continue::
    end

    return ghosts, requests
end

---Returns the blueprint tiles contained within a given item stack.
---@param item_stack LuaItemStack Must be a blueprint or a blueprint-book
---@return Tile[] tiles
function get_blueprint_tiles(item_stack)
    if item_stack.is_blueprint_book then
        local inventory = item_stack.get_inventory(defines.inventory.item_main) --[[@as LuaInventory]]
        return get_blueprint_tiles(inventory[item_stack.active_index])
    else
        return (item_stack.get_blueprint_tiles() or {})
    end
end

---Processes blueprint entities and tiles to generate item request counts.
---@param entities BlueprintEntity[]? Array of blueprint entities
---@param tiles table array of blueprint tiles
---@return table requests
function get_blueprint_counts(entities, tiles)
    local requests = {}
    local cache = {}
    local base_quality = get_base_quality()

    -- Iterate over blueprint entities
    if entities then
        for _, entity in pairs(entities) do
            local entity_name = entity.name
            local entity_quality = entity.quality or base_quality

            if not cache[entity_name] then
                local prototype = prototypes.entity[entity_name]
                cache[entity_name] = {
                    item=prototype.items_to_place_this and prototype.items_to_place_this[1] or nil
                }
            end

            -- If entity is associated with item, increment request for that item by `item.count`
            local item = cache[entity_name].item
            if item then
                local name_and_quality = item.name .. "+" .. entity_quality

                requests[name_and_quality] = requests[name_and_quality] or make_empty_request(item.name, entity_quality)
                requests[name_and_quality].count = requests[name_and_quality].count + item.count
            end

            -- If entity has module requests, increment request for each module type
            local item_requests = entity.items
            if item_requests and next(item_requests) then
                for _, item_request in pairs(item_requests) do
                    local name = item_request.id.name --[[@as string]]
                    local quality = item_request.id.quality or base_quality--[[@as string]]
                    local name_and_quality = name .. "+" .. quality

                    requests[name_and_quality] = requests[name_and_quality] or make_empty_request(name, quality)
                    requests[name_and_quality].count = requests[name_and_quality].count + 1
                end
            end
        end
    end

    -- Iterate over blueprint tiles
    for _, tile in pairs(tiles) do
        if not cache[tile.name] then
            local prototype = prototypes.tile[tile.name]
            cache[tile.name] = {
                item=prototype.items_to_place_this and prototype.items_to_place_this[1] or nil
            }
        end

        -- If tile is associated with item, increment request for that item by `item.count`
        local item = cache[tile.name].item
        if item then
            local name_and_quality = item.name .. "+" .. base_quality

            requests[name_and_quality] = requests[name_and_quality] or make_empty_request(item.name, base_quality)
            requests[name_and_quality].count = requests[name_and_quality].count + item.count
        end
    end

    return requests
end

---Converts a given player's `Request` table to signals out of a constant combinator.
---@param player_index uint Player index
function make_combinator_blueprint(player_index)
    local playerdata = get_make_playerdata(player_index)

    -- Make sure constant combinator prototype exists
    local prototype = prototypes.entity["constant-combinator"]
    if not prototype then
        playerdata.luaplayer.print({"ghost-counter-message.missing-constant-combinator-prototype"})
        return
    end

    local requests = playerdata.job.requests_sorted
    local combinator = {
        entity_number=1,
        name="constant-combinator",
        position={1 - 0.5, 0},
        direction=4,
        control_behavior={sections={sections={{index=1, filters={}}}}}
    }

    local filters = combinator.control_behavior.sections.sections[1].filters
    for _, request in ipairs(requests) do
        if request.count > 0 then
            filters[#filters + 1] = {type="item", name=request.name, quality=request.quality,
                comparator="=", count=math.min(2147483647, request.count), index=#filters + 1}
        end
    end

    -- Try to clear the cursor
    local is_successful = playerdata.luaplayer.clear_cursor()

    if is_successful then
        playerdata.luaplayer.cursor_stack.set_stack("blueprint")
        playerdata.luaplayer.cursor_stack.set_blueprint_entities({combinator})
        playerdata.luaplayer.cursor_stack_temporary = true
    else
        playerdata.luaplayer.print({"ghost-counter-message.failed-to-clear-cursor"})
    end
end

---Deletes requests with zero ghosts from the `job.requests` table.
---@param player_index uint Player index
function remove_empty_requests(player_index)
    local playerdata = get_make_playerdata(player_index)
    for name, request in pairs(playerdata.job.requests) do
        if request.count <= 0 then playerdata.job.requests[name] = nil end
    end
end

---Updates table of `Request`s with inventory and cursor stack contents.
---@param player_index uint Player index
function update_inventory_info(player_index)
    local playerdata = get_make_playerdata(player_index)
    local cursor_stack = playerdata.luaplayer.cursor_stack
    local character = playerdata.luaplayer.character
    local inventory = (character and character.get_main_inventory()) or playerdata.luaplayer.get_main_inventory()
    local requests = playerdata.job.requests

    -- Iterate over each request and get the count in inventory
    if inventory then
        for _, request in pairs(requests) do
            request.inventory = inventory.get_item_count({name=request.name, quality=request.quality}) or 0
        end
    end

    -- Add cursor contents to request count
    if cursor_stack and cursor_stack.valid_for_read then
        local name_and_quality = cursor_stack.name .. "+" .. cursor_stack.quality.name
        if requests[name_and_quality] then
            local request = requests[name_and_quality]
            request.inventory = request.inventory + cursor_stack.count
        end
    end
end

--- Refresh the displayed effective demand after any request writes.
function update_logistics_info(player_index)
    Requests.read(get_make_playerdata(player_index))
end

function update_one_time_logistic_requests(player_index)
    Requests.update(get_make_playerdata(player_index))
    update_logistics_info(player_index)
end

function make_one_time_logistic_request(player_index, key)
    if Requests.make(get_make_playerdata(player_index), key) then
        register_inventory_monitoring(true)
        register_logistics_monitoring(true)
        register_update(player_index, game.tick)
    end
    update_logistics_info(player_index)
end

function clear_one_time_request(player_index, key)
    Requests.clear(get_make_playerdata(player_index), key)
    update_logistics_info(player_index)
end

function cancel_all_one_time_requests(player_index)
    local data = get_make_playerdata(player_index)
    local keys = {}
    for key in pairs(data.logistic_requests) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do Requests.clear(data, key) end
    update_logistics_info(player_index)
end

---Returns the yield of a given item from a single craft of a given recipe.
---@param item_name string Item name
---@param recipe LuaRecipePrototype Recipe prototype
---@return number
function get_yield_per_craft(item_name, recipe)
    local yield = 0

    for _, product in pairs(recipe.products) do
        if product.type == "item" and product.name == item_name then
            yield = yield + product_amount(product)
        end
    end

    return yield
end

---Returns the number of times an item is set to be produced by a given character, taking into
---account their crafting queue contents.
---@param character LuaEntity Character entity
---@param item_name string Name of item to craft
---@return uint item_count
function get_item_count_from_character_crafting_queue(character, item_name)
    if character.crafting_queue_size == 0 then return 0 end

    local relevant_recipes = prototypes.get_recipe_filtered{
        {filter="has-product-item", elem_filters={{filter="name", name=item_name}}},
        {filter="hidden-from-player-crafting", invert=true, mode="and"}
    }
    local unique_recipes = {} --[[@as table<string, uint>]]
    local item_count = 0

    -- Create a list of unique and relevant recipes in the crafting queue
    for _, queue_item in pairs(character.crafting_queue) do
        local recipe_name = queue_item.recipe
        if not queue_item.prerequisite and (unique_recipes[recipe_name] or relevant_recipes[recipe_name]) then
            unique_recipes[recipe_name] = (unique_recipes[recipe_name] or 0) + queue_item.count
        end
    end

    -- Count number of `name` items that will ultimately be produced by recipes in crafting queue
    for recipe_name, n_crafts in pairs(unique_recipes) do
        local yield_per_craft = get_yield_per_craft(item_name, relevant_recipes[recipe_name])
        item_count = item_count + math.floor(yield_per_craft * n_crafts)
    end

    return item_count --[[@as uint]]
end

---Crafts a given item; amount to craft based on the corresponding request for that item.
---@param player_index uint Player index
---@param request Request Request data
---@return "no-character"|"cannot-craft-quality"|"no-crafts-needed"|"attempted" result
---@return uint? items_crafted Number of items crafted
function craft_request(player_index, request)
    -- Abort if no player character
    local playerdata = get_make_playerdata(player_index)
    local character = playerdata.luaplayer.character
    if not character then return "no-character" end

    -- Abort if player already has more of item in inventory than needed
    if request.inventory >= request.count then return "no-crafts-needed" end

    -- Abort if quality of item is higher than a player can craft
    if prototypes.quality[request.quality].level ~= 0 then return "cannot-craft-quality" end

    -- Calculate item need; abort if 0 (or less)
    local crafting_yield = get_item_count_from_character_crafting_queue(character, request.name)
    local item_need = request.count - request.inventory - crafting_yield
    local original_need = item_need
    if item_need <= 0 then return "no-crafts-needed" end

    local crafting_recipes = prototypes.get_recipe_filtered{
        {filter="has-product-item", elem_filters={{filter="name", name=request.name}}},
        {filter="hidden-from-player-crafting", invert=true, mode="and"}
    }

    for recipe_name, recipe in pairs(crafting_recipes) do
        local yield_per_craft = get_yield_per_craft(request.name, recipe)
        if yield_per_craft > 0 then
            local needed_crafts = math.min(4294967295, math.ceil(item_need / yield_per_craft))
            local actual_crafts = character.begin_crafting{recipe=recipe_name, count=needed_crafts, silent=true}
            item_need = item_need - math.floor(actual_crafts * yield_per_craft)
            if item_need <= 0 then break end
        end
    end

    return "attempted", original_need - item_need
end

---Registers that a change in data tables has occured and marks the responsible player as having
---data updates to process.
---@param player_index uint Player index
---@param tick number Tick during which the data update occurred
function register_update(player_index, tick)
    local playerdata = get_make_playerdata(player_index)

    -- Mark player as having a data update, in order for it to get reprocessed
    playerdata.has_updates = true

    -- Record the tick in which the update was registered
    storage.last_event = tick

    -- Register nth_tick handler if needed
    register_nth_tick_handler(true)
end

---Registers/unregisters on_nth_tick event handler.
---@param state any
function register_nth_tick_handler(state)
    if state and not storage.events.nth_tick then
        storage.events.nth_tick = true
        script.on_nth_tick(storage.settings.min_update_interval, on_nth_tick)
    elseif state == false and storage.events.nth_tick then
        storage.events.nth_tick = false
        ---@diagnostic disable-next-line
        script.on_nth_tick(nil)
    end
end

---Registers/unregisters event handlers for inventory or player cursor stack changes.
---@param state boolean Determines whether to register or unregister event handlers
function register_inventory_monitoring(state)
    if state and not storage.events.inventory then
        storage.events.inventory = true

        script.on_event(defines.events.on_player_main_inventory_changed,
            on_player_main_inventory_changed)
        script.on_event(defines.events.on_player_cursor_stack_changed,
            on_player_main_inventory_changed)
        script.on_event(defines.events.on_object_destroyed, on_ghost_destroyed)
    elseif state == false and storage.events.inventory then
        storage.events.inventory = false

        script.on_event(defines.events.on_player_main_inventory_changed, nil)
        script.on_event(defines.events.on_player_cursor_stack_changed, nil)
        script.on_event(defines.events.on_object_destroyed, nil)
    end
end

---Registers/unregisters event handlers for player logistic slot changes.
---@param state boolean Determines whether to register or unregister event handlers
function register_logistics_monitoring(state)
    if state and not storage.events.logistics then
        storage.events.logistics = true
        script.on_event(defines.events.on_entity_logistic_slot_changed,
            on_entity_logistic_slot_changed)
    elseif state == false and storage.events.logistics then
        storage.events.logistics = false
        script.on_event(defines.events.on_entity_logistic_slot_changed, nil)
    end
end

---Iterates over global playerdata table and determines whether any connected players have their
---mod GUI open.
---@return boolean
function is_inventory_monitoring_needed()
    for _, playerdata in pairs(storage.playerdata) do
        if (playerdata.is_active or next(playerdata.logistic_requests)) and
            playerdata.luaplayer.connected then return true end
    end
    return false
end

---Iterates over the global playerdata table and checks to see if any one-time logistic requests
---are still unfulfilled.
---@return boolean
function is_logistics_monitoring_needed()
    for _, playerdata in pairs(storage.playerdata) do
        if (playerdata.is_active or next(playerdata.logistic_requests)) and
            playerdata.luaplayer.connected then return true end
    end
    return false
end
