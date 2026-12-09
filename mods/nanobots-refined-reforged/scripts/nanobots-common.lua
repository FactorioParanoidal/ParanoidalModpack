

NanobotsCommon = {}

local events = require('scripts/events')
local build_payment = require('scripts/build-payment')
local paranoidal_debug = require('paranoidal-debug-chat')

-- A prototype box (array or named form) moved to `position`.
local function offset_area(box, position)
    local lt, rb = box.left_top or box[1], box.right_bottom or box[2]
    local px, py = position.x or position[1], position.y or position[2]
    return {
        left_top = {x = (lt.x or lt[1]) + px, y = (lt.y or lt[2]) + py},
        right_bottom = {x = (rb.x or rb[1]) + px, y = (rb.y or rb[2]) + py}
    }
end

local function position_key(position, surface_index)
    return (surface_index and (surface_index .. ':') or '') .. position.x .. ',' .. position.y
end

local moveable_types = {
    car = true, ['spider-vehicle'] = true, locomotive = true,
    ['cargo-wagon'] = true, ['fluid-wagon'] = true, ['artillery-wagon'] = true,
}
local blockable_types = {
    ['straight-rail'] = true, ['half-diagonal-rail'] = true, ['curved-rail-a'] = true, ['curved-rail-b'] = true,
    ['elevated-straight-rail'] = true, ['elevated-half-diagonal-rail'] = true,
    ['elevated-curved-rail-a'] = true, ['elevated-curved-rail-b'] = true,
    ['legacy-straight-rail'] = true, ['legacy-curved-rail'] = true,
}

local config = require('config')
--[[
NanobotsCommon.settings = {}

local function update_settings()
    local setting = settings['global']
    NanobotsCommon.settings = {
        build_tiles = setting['nanobots-nano-build-tiles'].value,
        cliff_limits = setting['nanobots-levelers-only-targeted-cliffs'].value,
        nature_all = setting['nanobots-levelers-destroy-targeted-nature'].value,
        fill_water = setting['nanobots-levelers-place-landfill'].value
    }
end
events.on(defines.events.on_runtime_mod_setting_changed, update_settings)
update_settings()
--]]

--functions that will be registered elsewhere
--constructor_ammo_fired
--leveler_ammo_fired

--forward declaration of functions, purely for ease of code reading
--*mostly* in the same order they're defined
local nano_repairable_entity
local does_entity_have_contents
local can_player_insert_contents
local are_items_under_ghost
local get_all_items_under_ghost
local are_non_pending_items_under_ghost
local get_quality_placing_items
local get_total_requests

local NanobotActions = {}

local create_nano_returners
local complete_build_action
local complete_deconstruct_action
local complete_upgrade_action
local complete_upgrade_tile_action
local complete_pave_action
local complete_automatic_action

local does_player_have_items
local does_inventory_have_items
local does_player_have_any
local does_inventory_have_any
local can_player_insert
local can_player_insert_any

local remove_any_from_player
local remove_items_from_player
local remove_any_from_inventory
local remove_items_from_inventory
local transfer_requested_from_player

local cheat_empty_inventory
local cheat_remove_all_requests
local cheat_insert_all_requests

local insert_items_to_player
local insert_contents_to_player
local insert_requested_to_player
local insert_or_spill_items

local insert_pending_action
local remove_pending_action
local is_pending
local refund_pending
local watch_projectile
local flight_destroyed
local paid_projectile

local clone_item_stack
local clone_item_stacks
local make_items_quality

local create_projectile

-- ----Event Listeners---- --

local function script_event_triggered(event)
    if not event.effect_id:match("^nano.*") then
        --not our event
        return
    end
    
    local source = event.source_entity
    local target = event.target_position
    
    if not (source and source.valid) then return end -- the flight's destruction handler refunds an orphan
    if source.name == 'nano-upgrade-source' then
        local data = storage.nano_upgrade_sources and storage.nano_upgrade_sources[source.unit_number]
        if not (data and data.marker == source and data.surface_index == event.surface_index) then return end
        local actor, owner = data.actor, data.player
        if not (actor and actor.valid and owner and owner.valid and owner.character == actor and actor.player == owner) then return end
        if actor.surface ~= source.surface then return end -- the flight retires and refunds rather than mining another world
        if not target then return end
        if event.effect_id == 'nano-upgrade' then
            complete_upgrade_action(owner, target, event.surface_index, actor, source)
        elseif event.effect_id == 'nano-build' then
            complete_build_action(owner, target, event.surface_index, actor, source)
        elseif event.effect_id == 'nano-pave' then
            complete_pave_action(owner, target, event.surface_index, actor, source)
        elseif event.effect_id == 'nano-returners' then
            create_nano_returners(actor, target)
        end
        return
    end

    if source.type ~= 'character' then return end -- LuaEntity.player is a Character-only attribute
    local player = source.player
    if not player then
        paranoidal_debug.print("Отладка Nanobots: у исходной сущности события нет связанного игрока")
        return
    end
    
    if event.effect_id == "nano-constructor" then
        constructor_ammo_fired(player, target)
    elseif event.effect_id == "nano-leveler" then 
        leveler_ammo_fired(player, target)
    elseif event.effect_id == "nano-returners" then
        create_nano_returners(source, target)
    elseif target then
        local surface_index = event.surface_index
        if event.effect_id == "nano-build" then
            complete_build_action(player, target, surface_index, source)
        elseif event.effect_id == "nano-deconstruct" then
            complete_deconstruct_action(player, target, surface_index, source)
        elseif event.effect_id == "nano-upgrade" then
            -- Character-sourced upgrades predate flight tokens. Retire a legacy debit,
            -- never consume the current cell's upgrade on behalf of this impact.
            is_pending(target, surface_index)
        elseif event.effect_id == "nano-pave" then
            complete_pave_action(player, target, surface_index, source)
        elseif event.effect_id == "nano-auto" then
            complete_automatic_action(player, target, surface_index, source)
        end
    end
end
events.on(defines.events.on_script_trigger_effect, script_event_triggered)

-- ----Public functions---- --

--also functions as an initial check on if it IS a potential constructor target
--- @param entity LuaEntity
--- @param player LuaPlayer
--- @return string|nil
function NanobotsCommon.get_constructor_target_type(entity, player, known_damaged)
    if not entity.valid then
        return nil
    end
  
  
    if entity.to_be_deconstructed() then 
        if entity.type ~= "cliff" then
            if does_entity_have_contents(entity) then
                return "empty"
            else
                return "deconstruct"
            end
        else
            return "explode_cliff"
        end
    end
    
    if entity.force_index ~= player.force_index then
        return nil 
    end
    
    if entity.to_be_upgraded() then 
        return "upgrade"
    end
    
    if entity.name == 'entity-ghost' then
        if not are_items_under_ghost(entity) then
            return "build"
        else
            return "clear_ground"
        end
    end
    
    if entity.name == 'tile-ghost' and settings.get_player_settings(player)["nanobots-nano-build-tiles"].value then  
        local surface = entity.surface
        local existing_tile = surface.get_tile(entity.position).prototype
        local proto = entity.ghost_prototype
        
        if existing_tile.mineable_properties.minable and existing_tile.is_foundation == proto.is_foundation then
            return "upgrade_tile"
        else
            return "build_tile"
        end
    end
    
    if nano_repairable_entity(entity, known_damaged) then
        return "repair"
    end
    
    if entity.name == 'item-request-proxy' then  
        if entity.removal_plan[1] then
            return "removal_request"
        else
            return "insert_request"
        end
    end
    
    return nil
end

--also functions as an initial check on if it IS a potential leveler target
--- @param entity LuaEntity
--- @param player LuaPlayer
--- @return string|nil
function NanobotsCommon.get_leveler_target_type(entity, player)
    if not entity.valid then
        return nil
    end
    
    if entity.object_name == "LuaEntity" then
    
        if entity.type == "tree" then
            return "destroy_tree"
        end
        
        if entity.type == "simple-entity" and entity.prototype.count_as_rock_for_filtered_deconstruction then
            return "destroy_rock"
        end
        
        if entity.type == "cliff" then
            if entity.to_be_deconstructed() or 
                        not settings.get_player_settings(player)["nanobots-levelers-only-targeted-cliffs"].value then
                return "explode_cliff"
            end
        end
    elseif entity.object_name == "LuaTile" then
        --not an entity, actually
        
        if entity.collides_with("water_tile") 
                    and settings.get_player_settings(player)["nanobots-levelers-place-landfill"].value then
            return "fill_water"
        end
        
    end
    
end

--checks for conditions that might make an entity an invalid target for an action
--For example, a deconstruct action on a non-minable entity 
--- @param entity LuaEntity
--- @param action string
--- @param player LuaPlayer
--- @return boolean
function is_valid_nanobot_target(entity, action, player)
    if not (entity and entity.valid) then
        return false
    end
    
    if is_pending(entity.position, entity.surface.index) then
        return false
    end
    
    if action == "deconstruct" then
        if not entity.minable then
            return false
        end
        return true --other deconstructions should be valid
    end
    
    if action == "explode_cliff" then
        if not (player.force.technologies['nanobots-cliff'].researched or
                player.force.technologies['cliff-explosives'].researched) then
            return false --can't explode a cliff without explosives
        end
        
        local pdata = storage.players[player.index]
        if pdata.cliff_bomb ~= nil and pdata.cliff_bomb.valid then
            --prevent wasting explosives by allowing only one cliff bomb at once
            return false
        end
        return true
    end
    
    if action == "upgrade" then
        local upgrade, upgrade_quality = entity.get_upgrade_target()
        if upgrade then
            if upgrade.name ~= entity.name or entity.quality ~= upgrade_quality then
                return true
            end
            return false --upgrade target is same as current entity?
        end
        return false --upgrade without a target??
    end
    
    if action == "repair" then
        -- A single cloud is enough to tell that the entity is already being repaired.
        return entity.surface.count_entities_filtered {
            name = 'nano-cloud-small-repair', position = entity.position, limit = 1,
        } == 0
    end
    
    if action == "build" then
        if not entity.surface.can_place_entity { name = entity.ghost_name, 
                                                position = entity.position, 
                                                direction = entity.direction, 
                                                force = entity.force } then
            return false
            --this usually means that the player (or another entity) is standing where the ghost must go
        end
    end
    
    if action == "clear_ground" then
        return are_non_pending_items_under_ghost(entity)
    end
    
    if action == "removal_request" then
        return entity.removal_plan[1] 
               and entity.proxy_target 
               and entity.proxy_target.valid 
               and not entity.proxy_target.to_be_deconstructed()
    end
    
    if action == "insert_request" then
        return entity.insert_plan[1] 
               and entity.proxy_target 
               and entity.proxy_target.valid 
               and not entity.proxy_target.to_be_deconstructed()
    end
    
    if action == "destroy_tree" or action == "destroy_rock" then
        if entity.to_be_deconstructed() and 
                    not settings.get_player_settings(player)["nanobots-levelers-destroy-targeted-nature"].value then
            return false
        end
        --because "deconstruct" implies getting materials back, and levelers *destroy* entities
        
        local cloud_name
        if action == "destroy_tree" then
            cloud_name = 'nano-cloud-small-termites'
        else --action == "destroy_rock"
            cloud_name = 'nano-cloud-small-lithotrophs'
        end
        
        return entity.surface.count_entities_filtered {
            name = cloud_name, position = entity.position, limit = 1,
        } == 0
    end
    
    --all other types cannot be invalid
    return true
end

--Checks if the player's inventory has the needed supplies for the given action.
--This also checks if the inventory has space for actions which add items.
--- @param entity LuaEntity
--- @param action string
--- @param player LuaPlayer
--- @return boolean
function has_supplies_for_nanobot_action(entity, action, player)
    if player.cheat_mode then
        --in cheat mode nanobots don't require supplies
        return true
    end
    
    if action == "repair" or action == "destroy_tree" or action == "destroy_rock" then
        return true --these actions require no additional material
    end
    
    if action == "explode_cliff" then
        if player.force.technologies['nanobots-cliff'].researched then
            return does_player_have_any(config.USABLE_EXPLOSIVES, player)
        else
            return does_player_have_items({ name = 'cliff-explosives', count = 1 }, player)
        end
    end
    
    if action == "empty" then
        return can_player_insert_contents(entity, player)
    end
    
    if action == "deconstruct" then
        return true
        --TODO: check if player can hold mining results
    end
    
    if action == "upgrade" then
        local prototype, quality = entity.get_upgrade_target()
        return prototype and quality and does_player_have_any(get_quality_placing_items(prototype, quality), player) or false
        --TODO: check if player can hold mining results
    end
    
    if action == "build" or action == "build_tile" or action == "upgrade_tile" then
        local prototype = entity.ghost_prototype
        local quality = entity.quality
        return does_player_have_any(get_quality_placing_items(prototype, quality), player)
    end
    --TODO: combine upgrade with build and/or deconstruct in some way?
    
    if action == "insert_request" then
        local requests = entity.item_requests
        return does_player_have_any(requests, player, true)
    end
    
    if action == "removal_request" then
        local requests = get_total_requests(entity.removal_plan, false, entity.proxy_target)
        return can_player_insert_any(requests, player, true)
    end
    
    if action == "clear_ground" then
        local item_stacks = get_all_items_under_ghost(entity)
        return can_player_insert_any(item_stacks, player)
    end
    
    if action == "fill_water" then
        return does_player_have_items({name = "landfill", count = 1}, player, true)
    end
    
    --there should be no other cases
    paranoidal_debug.print("Недопустимый тип действия нанобота: " .. action)
    return false
end

--Performs the given action to the given entity from the given player
--Assumes the appropriate checks have been already run
--- @param entity LuaEntity
--- @param action string
--- @param player LuaPlayer
--- @return boolean whether an action was successfully performed. True even if the action was only partially completed.
function perform_nanobot_action(entity, action, player)
    if NanobotActions[action] then
        return NanobotActions[action](entity, player)
    end
    
    return false
end

--- Get the radius to use based on tehnology and player defined radius
--- @param player LuaPlayer
--- @param nano_ammo LuaItemStack
function get_ammo_radius(player, nano_ammo)
    local data = storage.players[player.index]
    local modifier = player.force.get_ammo_damage_modifier(nano_ammo.prototype.ammo_category.name)
    local max_radius = config.BOT_RADIUS[modifier] or 7
    local custom_radius = data.ranges[nano_ammo.name] or max_radius
    return custom_radius <= max_radius and custom_radius or max_radius
end

--- Manually drain ammo, if it is the last bit of ammo in the stack pull in more ammo from inventory if available
--- @param player LuaPlayer the player object --- Todo Character?
--- @param ammo LuaItemStack the ammo itemstack
--- @return boolean #Ammo was drained
function ammo_drain(player, ammo, amount)
    if player.cheat_mode then
        return true
    end

    amount = amount or 1
    local name = ammo.name
    ammo.drain_ammo(amount)
    if not ammo.valid_for_read then
        local new = player.get_main_inventory().find_item_stack(name)
        if new then
            ammo.set_stack(new)
            new.clear()
        end
        return true
    end
end

-- ----Local functions---- --

--- Can nanobots repair this entity?
--- @param entity LuaEntity
--- @return boolean
nano_repairable_entity = function(entity, known_damaged)
    if not known_damaged and (entity.get_health_ratio() or 1) >= 1 then
        return false
    end
    if entity.has_flag('not-repairable') or entity.type:find('robot') then
        return false
    end
    if blockable_types[entity.type] and entity.minable == false then
        --TODO: spade, does this REALLY block repairs??
        return false
    end
    if moveable_types[entity.type] and entity.speed and entity.speed ~= 0 then
        return false
    end
    return next(entity.prototype.collision_mask.layers) ~= nil
end

--- Checks to see if the given entity has any item contents
--- @param entity LuaEntity the entity to check for contents
--- @return boolean
does_entity_have_contents = function(entity)
    
    for i = 1, entity.get_max_inventory_index() do
        local inv = entity.get_inventory(i)
        if inv ~= nil then
            if not inv.is_empty() then
                return true
            end
        end
    end
    
    return false
end

--- Scan the ground under a ghost entities collision box for items
--- @param entity LuaEntity the entity object to scan under
--- @return boolean true if there are items, false otherwise
are_items_under_ghost = function(entity)
    local surface, position, bounding_box = entity.surface, entity.position, entity.ghost_prototype.selection_box
    local area = offset_area(bounding_box, position)
    return surface.count_entities_filtered({ name = 'item-on-ground', area = area, limit = 1 }) ~= 0
end

--- Scan the ground under a ghost entities collision box for items without pending actions and remove them,
--- returning them as an array of SimpleItemStack.
--- @param entity LuaEntity the entity object to scan under
--- @return ItemStackDefinition[] #array of ItemStackDefinition
get_all_items_under_ghost = function(entity)
    local item_stacks = {}
    local surface, position, bounding_box = entity.surface, entity.position, entity.ghost_prototype.selection_box
    local area = offset_area(bounding_box, position)
    for _, item_on_ground in pairs(surface.find_entities_filtered { name = 'item-on-ground', area = area }) do
        if not is_pending(item_on_ground.position, item_on_ground.surface.index) then
            table.insert(item_stacks, clone_item_stack(item_on_ground.stack))
        end
    end
    return item_stacks
end

are_non_pending_items_under_ghost = function(entity)
    --we have two options:
    --1. Get the roster of item stacks in the area, then check each for a pending_action (until finding one that isn't)
    --2. Get the *count* of item stacks, then deserialize all pending actions to see if they're in the area, and compare the two counts
    --Now that they're written out, 1 seems *likely* to be much faster, but it really depends on the speed difference between count_entities_filtered and find_entities_filtered. (After all, there shouldn't be THAT many pending actions to deserialize.)
    --...Like, two or three per player, probably. So. Yeah, actually, count is... probably faster?
    --Hard to be sure.
    --Well, option 2 is apparently not accurate. So.

    local surface, position, bounding_box = entity.surface, entity.position, entity.ghost_prototype.selection_box
    local area = offset_area(bounding_box, position)
    local ground_items = surface.find_entities_filtered({ name = 'item-on-ground', area = area })
    
    for _, item in pairs(ground_items) do
        if not is_pending(item.position, item.surface.index) then
            return true
        end
    end
    
    return false
end

--- Checks to see if the given player can insert ANY of the given entity's contents
--- @param entity LuaEntity
--- @param player LuaPlayer
--- @param boolean at_least_one 
--- @return boolean
can_player_insert_contents = function(entity, player, at_least_one)
    at_least_one = at_least_one or false

    for i = 1, entity.get_max_inventory_index() do
        local inv = entity.get_inventory(i)
        if inv == nil or not inv.valid then
            goto continue
        end
        
        if inv.is_empty() then
            goto continue
        end
        
        --inv is valid
        for i = 1, #inv do
            local stack = inv[i]
            if stack ~= nil and stack.count ~= 0 then
                local test_stack = clone_item_stack(stack)
                test_stack.count = math.min(test_stack.count, 10)
                if can_player_insert(test_stack, player, at_least_one) then
                    return true
                end
            end
        end
        
        ::continue::
    end
    
    return false
end

-- A scripted revive cannot hand PDS the physical stack that contains its stock.
-- Leave packed units for manual placement; only the ordinary shell can pay for a ghost.
local pds_bodies = {
    ['memory-unit'] = true, ['fluid-memory-unit'] = true,
    ['logistic-memory-unit-passive-provider'] = true, ['logistic-memory-unit-storage'] = true,
    ['logistic-memory-unit-buffer'] = true, ['logistic-memory-unit-requester'] = true,
}

--- Gets a list of items that can be used to create the given prototype at the given quality
--- @param prototype LuaEntityPrototype
--- @param quality QualityID
--- @return ItemStackDefinition[] the list of items that can create this entity
get_quality_placing_items = function(prototype, quality)
    if not (prototype and quality) then return {} end
    local base_items = prototype.items_to_place_this or {}
    local cloned = clone_item_stacks(base_items)
    if pds_bodies[prototype.name] and script.active_mods['paranoidal-deep-storage'] then
        local packed = prototype.name .. '-with-tags'
        for i = #cloned, 1, -1 do
            if cloned[i].name == packed then table.remove(cloned, i) end
        end
    end
    return make_items_quality(cloned, quality)
end

--- Converts an list of insert (or removal) plans into a list of item stacks to be inserted (or removed)
--- @param plans BlueprintInsertPlan[]
--- @param inserting boolean if true, stack sizes are determined by MAX_FILLING_STACK; if false, MAX_EMPTYING_STACK
--- @param entity LuaEntity|nil If given, copies stacks from the entity's inventory instead of building virtual stacks.
--- @return ItemStackDefinition[] the list of items requested
get_total_requests = function(plans, inserting, entity)
    local max_stack
    if inserting then
        max_stack = config.MAX_FILLING_STACK
    else
        max_stack = config.MAX_EMPTYING_STACK
    end
    
    local requests = {}
    for _, plan in pairs(plans) do
        
        if entity then
            for _, stack_pointer in pairs(plan.items.in_inventory or {}) do
                local inv = entity.get_inventory(stack_pointer.inventory)
                local slot = inv and inv[stack_pointer.stack + 1]
                if not (slot and slot.valid_for_read) then goto next_request end
                local stack = clone_item_stack(slot)
                if stack_pointer.count then
                    stack.count = math.min(stack.count, stack_pointer.count, max_stack)
                else
                    stack.count = 1
                end
                table.insert(requests, stack)
                ::next_request::
            end
            
        else
            local count = 0
            for _, stack in pairs(plan.items.in_inventory or {}) do
                count = count + (stack.count or 1)
            end
            if count > 0 then
                table.insert(requests, { name = plan.id.name, quality = plan.id.quality, count = math.min(count, max_stack) })
            end
        end
        
    end
    
    return requests
end

--- Performs the cliff deconstruct action
--- @param entity LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.explode_cliff(entity, player)
    if config.DEBUG then
        game.print("Вызов NA:explode_cliff")
    end
    
    local pdata = storage.players[player.index]
    if pdata.cliff_bomb ~= nil and pdata.cliff_bomb.valid then
        --prevent wasting explosives by allowing only one cliff bomb at once
        return false
    end
    
    if not player.cheat_mode then 
        if player.force.technologies['nanobots-cliff'].researched then
            remove_any_from_player(config.USABLE_EXPLOSIVES, player, false, true)
        else
            remove_items_from_player({ name = 'cliff-explosives', count = 1 }, player, false, true)
        end
    end

    pdata.cliff_bomb = create_projectile('nano-projectile-cliff-bomb', entity.surface, player.character.position, entity.position)
    --the projectile does the actual cliff destroying part
    
    return true
end

--- Performs the build (entity) action
--- @param ghost LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed. True even if the action was only partially completed.
function NanobotActions.build(ghost, player)
    if config.DEBUG then
        game.print("Вызов NA:build")
    end
    
    if are_items_under_ghost(ghost) then
        return false
    end
    
    if not ghost.surface.can_place_entity { name = ghost.ghost_name, position = ghost.position, direction = ghost.direction, force = ghost.force } then
        return false
    end
    
    local proto = ghost.ghost_prototype
    local quality = ghost.quality --I guess? they didn't make this clear
    
    local placing_item, payment_box, from_stack, short
    if not player.cheat_mode then
        placing_item, payment_box, from_stack, short = build_payment.take(player.get_main_inventory(),
            get_quality_placing_items(proto, quality), remove_any_from_inventory)
        if short then
            refund_pending({item=placing_item, payment_box=payment_box, player=player}, ghost.surface_index, ghost.position)
            return false
        end
        
        if config.DEBUG then
            game.print("Предметы удалены")
        end
    else
        placing_item = { health = 1 }
    end
    
    if not placing_item then return false end
    return paid_projectile(ghost, player, {type = 'build', ghost = ghost, item = placing_item,
        payment_box = payment_box, from_stack = from_stack}, 'nano-projectile-constructors')
end

local function launch_upgrade(target, player, data, prototype, quality)
    if not (prototype and quality) or not insert_pending_action(target, data, player) then return false end
    data.target_name, data.target_quality = prototype.name, quality.name
    local paid = player.cheat_mode
    local inventory = not paid and player.get_main_inventory()
    if inventory then
        for _, cost in ipairs(get_quality_placing_items(prototype, quality)) do
            if does_inventory_have_items(cost, inventory) then
                local count = inventory.remove(cost)
                data.item = {name = cost.name, quality = cost.quality, count = count}
                paid = count == cost.count and count > 0
                break
            end
        end
    end
    if paid and watch_projectile(data, target, 'nano-projectile-upgraders') then return true end
    remove_pending_action(data.position, data.surface_index, player, 'upgrade', data.actor)
    refund_pending(data, data.surface_index, data.position)
    return false
end

--- Performs the upgrade (entity) action
--- @param entity LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed. True even if the action was only partially completed.
function NanobotActions.upgrade(entity, player)
    if config.DEBUG then
        game.print("Вызов NA:upgrade")
    end
    
    local actor = player.character
    if not (entity.valid and actor and actor.valid and entity.force_index == player.force_index
            and entity.surface == actor.surface and entity.to_be_upgraded()) then return false end
    local proto, quality = entity.get_upgrade_target()
    if not (proto and quality) or (proto.name == entity.name and quality == entity.quality) then return false end

    local data = {type = 'upgrade', entity = entity, force_index = player.force_index}
    return launch_upgrade(entity, player, data, proto, quality)
end

--- Performs the build tile action
--- @param ghost LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed. True even if the action was only partially completed.
function NanobotActions.build_tile(ghost, player)
    if config.DEBUG then
        game.print("Вызов NA:build_tile")
    end
    
    local placing_item
    if not player.cheat_mode then
        placing_item = remove_any_from_player(get_quality_placing_items(ghost.ghost_prototype, ghost.quality), player)
        if not placing_item then return false end
    end
    return paid_projectile(ghost, player, {type = 'build_tile', ghost = ghost, item = placing_item}, 'nano-projectile-constructors')
end

--- Performs the upgrade tile action
--- @param ghost LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed. True even if the action was only partially completed.
function NanobotActions.upgrade_tile(ghost, player)
    if config.DEBUG then
        game.print("Вызов NA:upgrade_tile")
    end
    
    local actor = player.character
    if not (actor and actor.valid and ghost.valid and ghost.surface == actor.surface and ghost.force_index == player.force_index) then return false end
    local data = {type = 'upgrade_tile', ghost = ghost, force_index = player.force_index}
    return launch_upgrade(ghost, player, data, ghost.ghost_prototype, ghost.quality)
end

--- Performs the empty (inventory before deconstruction) action
--- @param entity LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.empty(entity, player)
    if config.DEBUG then
        game.print("Вызов NA:empty")
    end
    
    if not player.cheat_mode then
        local success = insert_contents_to_player(entity, player, true)
        if not success then
            return false
        end
    else
        cheat_empty_inventory(entity)
    end
    
    create_projectile('nano-projectile-emptyers', entity.surface, player.character, entity.position)
    return true
end

--- Performs the deconstruct (non-cliff entity or tile) action
--- @param entity LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.deconstruct(entity, player)
    if config.DEBUG then
        game.print("Вызов NA:deconstruct")
    end
    
    if not entity.minable then
        return false
    end
    
    if config.DEBUG then
        game.print("Сущность можно добыть")
    end
    
    local data = { type = "deconstruct",
                   entity = entity,
                   player = player }
                   
    if not insert_pending_action(entity, data, player) then return false end
    
    create_projectile('nano-projectile-deconstructors', entity.surface, player.character, entity.position)
    return true
end

--- Performs the clear ground (below ghost before building) action
--- @param entity LuaEntity the ghost to clear under
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.clear_ground(ghost, player)
    if config.DEBUG then
        game.print("Вызов NA:clear_ground")
    end
    
    local surface, position, bounding_box = ghost.surface, ghost.position, ghost.ghost_prototype.selection_box
    local area = offset_area(bounding_box, position)
    local target_item = nil
    for _, item_on_ground in pairs(surface.find_entities_filtered { name = 'item-on-ground', area = area }) do
        local stack = clone_item_stack(item_on_ground.stack)
        if can_player_insert(stack, player) then
            if is_valid_nanobot_target(item_on_ground, "clear", player) then
                --this is mostly to check for if there's already a projectile targeting this item
                target_item = item_on_ground
                break
            end
        end
    end
    
    if not target_item then
        paranoidal_debug.print("Ошибка Nanobots: уборка с земли не нашла подходящих предметов")
        return false
    end
    
    if not target_item.valid then
        paranoidal_debug.print("Ошибка Nanobots: целевой предмет для уборки с земли недействителен!")
        return false
    end
    
    if not target_item.minable then
        paranoidal_debug.print("Ошибка Nanobots: целевой предмет для уборки с земли нельзя добыть!")
        return false
    end
    
    if config.DEBUG then
        game.print("Найдена стопка, которую можно добыть")
    end
    
    local data = { type = "deconstruct",
                   entity = target_item,
                   player = player }
    
    --the deconstruct algorithm should be able to handle it from here
    if not insert_pending_action(target_item, data, player) then return false end
    
    create_projectile('nano-projectile-deconstructors', surface, player.character, target_item.position)
    return true
end

--- Performs the repair action
--- @param entity LuaEntity the target
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.repair(entity, player)
    if config.DEBUG then
        game.print("Вызов NA:repair")
    end
    
    local data = { type = "repair" }
    
    if not insert_pending_action(entity, data, player) then return false end

    create_projectile('nano-projectile-repair', entity.surface, player.character, entity.position)
    --the projectile does the repairs
    --...Wow, this one is dead simple.
    
    return true
end

--- Performs the removal request action
--- @param request_proxy LuaEntity the targeted proxy
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.removal_request(request_proxy, player)
    if config.DEBUG then
        game.print("Вызов NA:removal_request")
    end
    
    local entity = request_proxy.proxy_target
    local plans = request_proxy.removal_plan
    
    if not player.cheat_mode then
        local success, plans = insert_requested_to_player(entity, plans, player, true)
        if not success then
            return false
        end
        if request_proxy.valid then request_proxy.removal_plan = plans end
    else
        cheat_remove_all_requests(entity, plans)
        if request_proxy.valid then request_proxy.removal_plan = nil end
    end
    
    create_projectile('nano-projectile-emptyers', entity.surface, player.character, entity.position)
    return true
end

--- Performs the insertion request action
--- @param request_proxy LuaEntity the targeted proxy
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.insert_request(request_proxy, player)
    if config.DEBUG then
        game.print("Вызов NA:insert_request")
    end
    
    local entity = request_proxy.proxy_target
    
    
    --[[
    local requests = request_proxy.item_requests
    for _, request in pairs(requests) do
        request.count = math.min(request.count, config.MAX_FILLING_STACK)
    end
    
    local removed = remove_any_from_player(requests, player, true)
    request_proxy.insert(removed) --this may not work, in which case we'll have to more closely mirror removal_request
    --nope, doesn't work at all
    --]]
    
    local plans = request_proxy.insert_plan
    
    
    local runner = player.cheat_mode and cheat_insert_all_requests or transfer_requested_from_player
    local success, remaining = runner(entity, plans, player, true)
    if not success then return false end
    if request_proxy.valid then request_proxy.insert_plan = remaining end
    
    create_projectile('nano-projectile-fillers', entity.surface, player.character, entity.position)
    return true
end

--- Performs the destroy tree action
--- @param tree LuaEntity the targeted tree
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.destroy_tree(tree, player)
    if config.DEBUG then
        game.print("Вызов NA:destroy_tree")
    end
    
    local data = { type = "destroy_tree" }
    
    if not insert_pending_action(tree, data, player) then return false end

    create_projectile('nano-projectile-termites', tree.surface, player.character, tree.position)
    
    return true
end

--- Performs the destroy rock action
--- @param rock LuaEntity the targeted rock
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.destroy_rock(rock, player)
    if config.DEBUG then
        game.print("Вызов NA:destroy_rock")
    end
    
    local data = { type = "destroy_rock" }
    
    if not insert_pending_action(rock, data, player) then return false end

    create_projectile('nano-projectile-lithotrophs', rock.surface, player.character, rock.position)
    
    return true
end

--- Performs the destroy rock action
--- @param tile LuaTile the targeted water tile
--- @param player LuaPlayer the player to perform the action
--- @return boolean whether an action was successfully performed.
function NanobotActions.fill_water(tile, player)
    if not tile.collides_with('water_tile') then return false end
    if config.DEBUG then
        game.print("Вызов NA:fill_water")
    end
    
    local placing_item
    if not player.cheat_mode then 
        placing_item = remove_any_from_player({{ name = 'landfill', count = 1 }}, player, false)
        if config.DEBUG then
            game.print("Предметы удалены")
        end
    end
    
    if not player.cheat_mode and not placing_item then return false end
    return paid_projectile(tile, player, {type = 'pave', tile = tile, item = placing_item}, 'nano-projectile-pavers')
end

--- @param entity LuaEntity the entity to return to (presumably a character)
--- @param position MapPosition the position to return from
create_nano_returners = function(entity, position)
    if config.DEBUG then
        game.print("Вызов create_nano_returners")
    end
    create_projectile('nano-projectile-return', entity.surface, position, entity, nil, 0.3)
    if config.DEBUG then
        game.print("Возвращающийся нанобот создан")
    end
end

--- @param player LuaPlayer the player that is building
--- @param target MapPosition the position of the entity to build
complete_build_action = function(player, target, surface_index, actor, marker)
    if config.DEBUG then
        game.print("Вызов complete_build_action")
    end
    
    local data = remove_pending_action(target, surface_index, player, 'build', actor, marker)
    if not data then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие постройки не найдено!")
        return false
    end
    
    if not (data.type == "build" or data.type == "build_tile") then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие для снаряда постройки не было постройкой!")
        return false
    end
    
    if data.player ~= player then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие постройки зарегистрировано за другим игроком!")
        return false
    end
    
    local ghost = data.ghost
    if not is_valid_nanobot_target(ghost) or ghost.force_index ~= player.force_index then
        if config.DEBUG then
            game.print("Цель постройки больше недействительна")
        end
        refund_pending(data, surface_index, data.position or target)
        return false
    end

    local tile_mode = ghost.name == "tile-ghost"
    local publish = not tile_mode and data.from_stack
    if publish and not build_payment.matches(data.payment_box, data.item) then
        refund_pending(data, surface_index, data.position or target)
        return false
    end
    local tags = publish and ghost.tags or nil
    local revived, entity = ghost.revive { raise_revive = not publish }
    if not revived then
        if config.DEBUG then
            game.print("Восстановление не удалось")
        end
        refund_pending(data, surface_index, data.position or target)
        return
    end
    
    if config.DEBUG then
        game.print("Призрак восстановлен")
    end

    if publish then
        if data.payment_box then data.payment_box.destroy() end
        if entity and entity.valid then
            if entity.health and entity.health > 0 then
                entity.health = math.max(1, data.item.health * entity.max_health)
            end
            -- As for a normal revival, send the original tags exactly once. A listener
            -- may sample health, damage the body, or replace it; do not write it again.
            script.raise_script_revive{entity=entity, tags=tags}
        end
    end
    if revived[1] then insert_or_spill_items(actor, revived, game.surfaces[surface_index], target) end
    if not publish and not tile_mode and entity and entity.valid and entity.health and entity.health > 0 then
        entity.health = (data.item and data.item.health or 1) * entity.max_health
    end
end

--- @param player LuaPlayer the player that is deconstructing
--- @param target MapPosition the position of the entity to deconstruct
complete_deconstruct_action = function(player, target, surface_index, actor)
    if config.DEBUG then
        game.print("Вызов complete_deconstruct_action")
    end
    
    local data = remove_pending_action(target, surface_index, player, 'deconstruct', actor)
    if not data then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие демонтажа не найдено!")
        return false
    end
    
    if data.type ~= "deconstruct" then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие для снаряда демонтажа не было демонтажем!")
        return false
    end
    
    if data.player ~= player then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие демонтажа зарегистрировано за другим игроком!")
        return false
    end
    
    local entity = data.entity
    
    if not is_valid_nanobot_target(entity) then
        if config.DEBUG then
            game.print("Цель демонтажа больше недействительна")
        end
        
        return false
    end
    
    if entity.name == 'deconstructible-tile-proxy' then
        local tile = entity.surface.get_tile(target)
        if tile then
            player.mine_tile(tile)
            entity.destroy()
        end
    else
        player.mine_entity(entity)
    end
    
    if config.DEBUG then
        game.print("Демонтаж выполнен успешно")
    end
end

--- @param player LuaPlayer the player that is building
--- @param target MapPosition the position of the entity to build
complete_upgrade_action = function(player, target, surface_index, actor, marker)
    if config.DEBUG then
        game.print("Вызов complete_upgrade_action")
    end
    
    local data = remove_pending_action(target, surface_index, player, 'upgrade', actor, marker)
    if not data then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие улучшения не найдено!")
        return false
    end
    
    if data.player ~= player then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие улучшения зарегистрировано за другим игроком!")
        return false
    end
    
    if data.type == "upgrade_tile" then
        complete_upgrade_tile_action(player, target, data)
        return
    end
    
    if data.type ~= "upgrade" then
        paranoidal_debug.print("Ошибка Nanobots: ожидаемое действие для снаряда улучшения не было улучшением!")
        return false
    end
    
    local entity = data.entity
    if not (not data.cancelled and entity and entity.valid and entity.surface.index == surface_index and
            entity.force_index == data.force_index and player.force_index == data.force_index and
            position_key(entity.position) == position_key(target) and entity.to_be_upgraded()) then
        refund_pending(data, surface_index, target)
        return false
    end

    local surface = entity.surface
    local prototype, quality = entity.get_upgrade_target()
    if not (prototype and quality and prototype.name == data.target_name and quality.name == data.target_quality) then
        refund_pending(data, surface_index, target)
        return false
    end
    local belt_type = entity.type == 'underground-belt' and entity.belt_to_ground_type or nil
    
    if config.DEBUG then
        game.print("Попытка создать сущность")
    end
    
    local upgrade = surface.create_entity({
        name = prototype.name,
        position = target,
        direction = entity.direction,
        quality = quality,
        force = player.force,
        fast_replace = true,
        player = player,
        raise_built = true,
        spill = true,
        move_stuck_players = true,
        type = belt_type
    })
    
    if config.DEBUG then
        game.print("Вызов create_entity прошёл успешно")
    end

    if not upgrade then
        if config.DEBUG then
            game.print("Не удалось улучшить (create_entity)")
        end
        refund_pending(data, surface_index, target)
        return false
    end
    if not upgrade.valid then return end -- a script_raised_built listener may have replaced it
    
    --because we're building by script, it doesn't automatically show build effects
    surface.play_sound { path = "entity-build/" .. upgrade.prototype.name, position = upgrade.position }
    upgrade.create_build_effect_smoke()
    
    if upgrade.health > 0 then 
        upgrade.health = (data.item and data.item.health or 1) * upgrade.max_health
    end
    
    if config.DEBUG then
        game.print("Улучшение выполнено успешно")
    end

end

--- @param player LuaPlayer the player that is building
--- @param target MapPosition the position of the entity to build
complete_upgrade_tile_action = function(player, target, data)
    if config.DEBUG then
        game.print("Вызов complete_upgrade_tile_action")
    end
    
    if not (data.type == "upgrade_tile") then
        paranoidal_debug.print("Ошибка Nanobots: в методе улучшения плитки передано действие не типа «улучшение плитки»!")
        return false
    end
    
    local ghost = data.ghost
    if not (ghost and ghost.valid and ghost.force_index == player.force_index and
            ghost.ghost_prototype.name == data.target_name and ghost.quality.name == data.target_quality and
            data.force_index == player.force_index and ghost.surface.index == data.surface_index and
            position_key(ghost.position) == position_key(target)) then
        refund_pending(data, data.surface_index, target)
        return false
    end

    local surface = ghost.surface
    local existing_tile = surface.get_tile(target)
    local target_tile = {name = ghost.ghost_name, position = target}
    local tile_was_mined = player.mine_tile(existing_tile)

    if not tile_was_mined then
        if config.DEBUG then
            game.print("Не удалось добыть старую плитку")
        end
        refund_pending(data, surface.index, target)
        return false
    end
    
    if config.DEBUG then
        game.print("Старая плитка добыта")
    end

    surface.set_tiles({target_tile}, true, true, true, true)
    
    --because we're building by script, it doesn't automatically show build effects
    surface.play_sound { path = "tile-build-small/" .. target_tile.name, position = target }
    
end

--- @param player LuaPlayer the player that is building
--- @param target MapPosition the position of the tile to pave
complete_pave_action = function(player, target, surface_index, actor, marker)
    if config.DEBUG then
        game.print("Вызов complete_pave_action")
    end
    
    local data = remove_pending_action(target, surface_index, player, 'pave', actor, marker)
    if not data then
        paranoidal_debug.print("Ошибка Nanobots: не найдено отложенное действие укладки!")
        return false
    end
    
    if not (data.type == "pave") then
        paranoidal_debug.print("Ошибка Nanobots: отложенное действие для снаряда укладки не является укладкой!")
        return false
    end
    
    if data.player ~= player then
        paranoidal_debug.print("Ошибка Nanobots: отложенное действие укладки зарегистрировано для другого игрока!")
        return false
    end
    
    local surface = game.surfaces[surface_index]
    local position = data.position or target
    if surface and surface.get_tile(position).collides_with('water_tile') then
        local tile = {name = 'landfill', position = position}
        surface.set_tiles({tile}, true, 'abort_on_collision', true, true)
        if surface.valid and surface.get_tile(position).name == tile.name then return true end
    end
    refund_pending(data, surface_index, position)
    return false
end

--- Removes an action from pending_actions without any other effect.
--- Useful for actions which are completed by the projectile itself, such as repair and destroy_tree.
--- @param player LuaPlayer the player that is repairing
--- @param target MapPosition the position of the entity to repair
complete_automatic_action = function(player, target, surface_index, actor)
    if config.DEBUG then
        game.print("Вызов complete_automatic_action")
    end
    
    local data = remove_pending_action(target, surface_index, player, 'auto', actor)
    if not data then
        paranoidal_debug.print("Ошибка Nanobots: не найдено отложенное автоматическое действие!")
        return false
    end
    
    if data.type ~= "repair" and data.type ~= "destroy_tree" and data.type ~= "destroy_rock" then
        paranoidal_debug.print("Ошибка Nanobots: отложенное действие не относится к автоматическим действиям!")
        return false
    end
end

--- Checks the given inventory for the given stack
--- @param item_stack ItemStackDefinition ; the items to look for
--- @param inventory LuaInventory
--- @param at_least_one boolean ; if true, treats searching stack size as 1. Default false.
--- @return boolean
does_inventory_have_items = function(item_stack, inventory, at_least_one)
    at_least_one = at_least_one or false

    local count = inventory.get_item_count({name = item_stack.name, quality = item_stack.quality})
    if count >= item_stack.count or (count >= 1 and at_least_one) then
        return true
    end
    return false
end

--TODO: determine if "player has" functions should check the currently held stack
--(leaning no, but may change my mind in play)
--- Checks the given player's inventory for the given stack
--- @param item_stack ItemStackDefinition the items to look for
--- @param player LuaPlayer
--- @param at_least_one boolean; if true, treats searching stack size as 1. Default false.
--- @return boolean
does_player_have_items = function(item_stack, player, at_least_one)
    at_least_one = at_least_one or false
    
    local inv = player.get_main_inventory()
    if inv == nil then
        return false
    else
        return does_inventory_have_items(item_stack, inv, at_least_one)
    end
end

--- Checks the given inventory for any of the given stacks
--- @param item_stacks ItemStackDefinition[] the items to look for
--- @param inventory LuaInventory
--- @param at_least_one boolean; if true, treats searching stack sizes as 1. Default false.
--- @return boolean
does_inventory_have_any = function(item_stacks, inventory, at_least_one)
    at_least_one = at_least_one or false
    
    for _, stack in pairs(item_stacks) do
        if does_inventory_have_items(stack, inventory, at_least_one) then
            return true
        end
    end

    return false
end

--- Checks the given player's inventory for any of the given stacks
--- @param item_stacks ItemStackDefinition[] the items to look for
--- @param player LuaPlayer
--- @param at_least_one boolean; if true, treats searching stack sizes as 1. Default false.
--- @return boolean
does_player_have_any = function(item_stacks, player, at_least_one)
    at_least_one = at_least_one or false
    
    local inv = player.get_main_inventory()
    if inv == nil then
        return false
    else
        return does_inventory_have_any(item_stacks, inv, at_least_one)
    end
end

--- Checks if the given player's inventory can insert the given stack
--- @param item_stack ItemStackDefinition the items to check for insertion
--- @param player LuaPlayer
--- @param at_least_one boolean if true, will return true if at least one item can be inserted.
--- @return boolean
can_player_insert = function(item_stack, player, at_least_one)
    at_least_one = at_least_one or false

    local inv = player.get_main_inventory()
    if inv == nil then
        return false
    else
        if at_least_one then
            return inv.can_insert(item_stack)
        else
            return inv.get_insertable_count(item_stack) >= item_stack.count
        end
    end
end

--- Checks if the given player's inventory can insert at least one given stack
--- @param item_stacks ItemStackDefinition[] the items to check for insertion
--- @param player LuaPlayer
--- @param at_least_one boolean if true, will return true if at least one item can be inserted.
--- @return boolean
can_player_insert_any = function(item_stacks, player, at_least_one)
    at_least_one = at_least_one or false

    for _, stack in pairs(item_stacks) do
        if can_player_insert(stack, player, at_least_one) then
            return true
        end
    end
    
    return false
end

--- Removes the first of the given stacks that are in the player's inventory, from that inventory.
--- @param item_stacks ItemStackDefinition[] the items to look for
--- @param player LuaPlayer
--- @param at_least_one boolean; if true, will remove a partial stack. Default false.
--- @return SimpleItemStack the items actually removed
remove_any_from_player = function(item_stacks, player, at_least_one)
    at_least_one = at_least_one or false
    
    local inv = player.get_main_inventory()
    if inv == nil then
        return nil
    else
        return remove_any_from_inventory(item_stacks, inv, at_least_one)
    end
end

--- Removes the first of the given stacks that are in the player's inventory, from that inventory.
--- @param item_stacks ItemStackDefinition[] the items to look for
--- @param inventory LuaInventory
--- @param at_least_one boolean; if true, will match to a partial stack. Default false.
--- @return SimpleItemStack the items actually removed
remove_any_from_inventory = function(item_stacks, inventory, at_least_one)
    at_least_one = at_least_one or false

    for _, stack in pairs(item_stacks) do
        if does_inventory_have_items(stack, inventory, at_least_one) then
            local removed = clone_item_stack(stack)
            removed.count = remove_items_from_inventory(stack, inventory, at_least_one)
            return removed
        end
    end

    return nil
end

--- Removes the given stack from the given inventory
--- @param requested_stack ItemStackDefinition ; the items to look for
--- @param inventory LuaInventory
--- @return uint the number of items actually removed
remove_items_from_inventory = function(requested_stack, inventory, at_least_one)
    at_least_one = at_least_one or false

    local specification = {name = requested_stack.name, quality = requested_stack.quality}
    local count = inventory.get_item_count(specification)
    if count >= requested_stack.count or (count >= 1 and at_least_one) then
        return inventory.remove(requested_stack)
    end
    return nil
end

-- Grid requests have no inventory index. Revive a matching equipment ghost; never place
-- equipment in an arbitrary blank cell or substitute a different quality.
local function fill_equipment_request(entity, plan, player, free)
    local count = plan.items.grid_count or 0
    if count <= 0 then return false end
    local item = prototypes.item[plan.id.name]
    local equipment = item and item.place_as_equipment_result
    local grid = equipment and entity.grid
    if not grid then return false end
    local name, quality = equipment.name, plan.id.quality or 'normal'
    local cost = {name = plan.id.name, quality = quality, count = 1}
    local inventory = not free and player.get_main_inventory()
    if not free and not inventory then return false end
    local delivered = 0
    for _, ghost in ipairs(grid.equipment) do
        if ghost.valid and ghost.type == 'equipment-ghost' and ghost.ghost_name == name and ghost.quality.name == quality then
            if not free and inventory.remove(cost) ~= 1 then break end
            local installed = grid.revive(ghost)
            if installed and installed.valid and installed.type ~= 'equipment-ghost' then
                delivered = delivered + 1
                if not free or delivered >= count then break end
            elseif not free then
                refund_pending({item = cost, player = player}, entity.surface_index, entity.position)
                break
            end
        end
    end
    plan.items.grid_count = count - delivered
    return delivered > 0
end

--- Transfer one requested stack or one piece of equipment from the player.
--- @param entity LuaEntity
--- @param BlueprintInsertPlan[] plans
--- @param player LuaPlayer
--- @param boolean at_least_one 
--- @return boolean if any items were transferred
--- @return BlueprintInsertPlan[]|nil the plans that remain after the action
transfer_requested_from_player = function(entity, plans, player, at_least_one)
    at_least_one = at_least_one or false
    
    for i = 1, #plans do
        local plan = plans[i]
        local slots = plan.items.in_inventory or {}
        for j, stack_pointer in ipairs(slots) do
            local inv = entity.get_inventory(stack_pointer.inventory)
            local original_stack = inv and inv[stack_pointer.stack + 1]
            if not original_stack then goto try_next_slot end
            if original_stack.valid_for_read and (original_stack.name ~= plan.id.name or
                original_stack.quality.name ~= (plan.id.quality or 'normal')) then goto try_next_slot end
            local working_stack
            if original_stack ~= nil and original_stack.valid and original_stack.valid_for_read then
                working_stack = clone_item_stack(original_stack)
            else
                working_stack = { name = plan.id.name,
                                  quality = plan.id.quality,
                                  count = 0 }
            end
            --can't figure how to reliably get stack size, so we just have to hope there's no issues with that
            local count
            if stack_pointer.count then
                count = math.min(stack_pointer.count, 
                                 config.MAX_FILLING_STACK)
            else
                count = 1
            end
            
            working_stack.count = count
            if does_player_have_items(working_stack, player, at_least_one) then
                local player_stack = player.get_main_inventory().find_item_stack({name = working_stack.name, quality = working_stack.quality})
                local orig_player_stack_count = player_stack.count
                
                local transferred = original_stack.transfer_stack(player_stack, count)
                if not transferred then
                    if orig_player_stack_count == player_stack.count then
                        --none were transferred
                        paranoidal_debug.print("Ошибка Nanobots: не удалось переместить ни одного предмета из подходящих стеков!")
                        return false, plans
                    end
                    --some were transferred, so we can still work with this
                end
                
                --find the amount actually transferred
                count = orig_player_stack_count - player_stack.count
                if count < 0 then
                    paranoidal_debug.print("Ошибка Nanobots: перемещено отрицательное количество предметов?")
                    return false, plans
                end
                
                --we've successfully transferred, now for bookkeeping
                if stack_pointer.count then
                    stack_pointer.count = stack_pointer.count - count
                else
                    stack_pointer.count = 0
                end
                
                if stack_pointer.count == 0 then
                    table.remove(plan.items.in_inventory, j)
                    if #slots == 0 and not ((plan.items.grid_count or 0) > 0) then
                        table.remove(plans, i)
                    end
                end
                return true, plans
            end
            ::try_next_slot::
        end
        if fill_equipment_request(entity, plan, player, false) then
            if #slots == 0 and plan.items.grid_count == 0 then table.remove(plans, i) end
            return true, plans
        end
    end
    return false, plans
end

--- Removes the given stack from the given player's inventory
--- @param item_stack ItemStackDefinition the items to look for
--- @param player LuaPlayer
--- @return uint the number of items actually removed
remove_items_from_player = function(item_stack, player, at_least_one)
    at_least_one = at_least_one or false
    
    local inv = player.get_main_inventory()
    if inv == nil then
        return false
    else
        return remove_items_from_inventory(item_stack, inv, at_least_one)
    end
end

--- Empties all inventories of the given entity without sending the items anywhere.
--- @param entity LuaEntity the entity to empty
cheat_empty_inventory = function(entity)

    for i = 1, entity.get_max_inventory_index() do
        local inv = entity.get_inventory(i)
        if inv == nil or not inv.valid then
            goto continue
        end
        
        if inv.is_empty() then
            goto continue
        end
        
        --inv is valid and has contents
        inv.clear()
        
        ::continue::
    end
    
end

--- Removes all requested items from the given entity without sending them anywhere.
--- @param entity LuaEntity the entity to empty
cheat_remove_all_requests = function(entity, plans)
    for _, plan in pairs(plans) do
        for _, stack_pointer in pairs(plan.items.in_inventory or {}) do
            local inv = entity.get_inventory(stack_pointer.inventory)
            local stack = inv and inv[stack_pointer.stack + 1]
            if not (stack and stack.valid_for_read) then goto next_slot end
            
            local remove_count
            if stack_pointer.count then
                remove_count = math.min(stack.count, 
                                        stack_pointer.count)
            else
                remove_count = 1
            end
            
            stack.count = stack.count - remove_count
            ::next_slot::
        end
    end
end

--- Creates all requested items in the given entity with no cost.
--- @param entity LuaEntity the entity to empty
cheat_insert_all_requests = function(entity, plans, player)
    local remaining, worked = {}, false
    for _, plan in ipairs(plans) do
        local unfilled = {}
        for _, pointer in ipairs(plan.items.in_inventory or {}) do
            local inv = entity.get_inventory(pointer.inventory)
            local stack = inv and inv[pointer.stack + 1]
            local count = pointer.count or 1
            if stack and not stack.valid_for_read then
                local item = {name = plan.id.name, quality = plan.id.quality, count = count}
                if stack.can_set_stack(item) and stack.set_stack(item) then worked = true
                else unfilled[#unfilled + 1] = pointer end
            elseif stack and stack.name == plan.id.name and stack.quality.name == (plan.id.quality or 'normal') then
                stack.count = stack.count + count
                worked = true
            else
                unfilled[#unfilled + 1] = pointer
            end
        end
        if fill_equipment_request(entity, plan, player, true) then worked = true end
        if unfilled[1] or (plan.items.grid_count or 0) > 0 then
            plan.items.in_inventory = unfilled[1] and unfilled or nil
            remaining[#remaining + 1] = plan
        end
    end
    return worked, remaining
end

--- Inserts the given stack to the player's main inventory
--- @param stack ItemStackIdentification
--- @param player LuaPlayer
--- @return uint the number of items actually inserted
insert_items_to_player = function(stack, player)
    local inv = player.get_main_inventory()
    if inv == nil then
        return 0
    else
        return inv.insert(stack)
    end
end

--- Transfers the FIRST stack possible (up to config.MAX_EMPTYING_STACK) from the given entity's inventories to the player
--- @param entity LuaEntity
--- @param player LuaPlayer
--- @param boolean at_least_one 
--- @return boolean if any items were transferred
insert_contents_to_player = function(entity, player, at_least_one)
    at_least_one = at_least_one or false

    for i = 1, entity.get_max_inventory_index() do
        local inv = entity.get_inventory(i)
        if inv == nil or not inv.valid then
            goto continue
        end
        
        if inv.is_empty() then
            goto continue
        end
        
        --inv is valid
        for j = 1, #inv do
            local stack = inv[j]
            if stack ~= nil and stack.count ~= 0 then
                local test_stack = clone_item_stack(stack)
                test_stack.count = math.min(test_stack.count, config.MAX_EMPTYING_STACK)
                if can_player_insert(test_stack, player, at_least_one) then
                    test_stack.count = insert_items_to_player(test_stack, player)
                    if test_stack.count ~= 0 then
                        local count = inv.remove(test_stack)
                        if count ~= test_stack.count then
                            paranoidal_debug.print("Ошибка Nanobots: не удалось удалить все добавленные предметы!")
                            test_stack.count = test_stack.count - count
                            remove_items_from_player(test_stack, player)
                        end
                        return true
                    else
                        return false
                    end
                end
            end
        end
        
        ::continue::
    end
    
    return false
end

--- Transfers the FIRST stack possible (up to config.MAX_EMPTYING_STACK) in the removal plan from the given entity to the player
--- @param entity LuaEntity
--- @param BlueprintInsertPlan[] plans
--- @param player LuaPlayer
--- @param boolean at_least_one 
--- @return boolean if any items were transferred
--- @return BlueprintInsertPlan[]|nil the plans that remain after the action
insert_requested_to_player = function(entity, plans, player, at_least_one)
    at_least_one = at_least_one or false
    
    for i = 1, #plans do
        local plan = plans[i]
        
        for j, stack_pointer in ipairs(plan.items.in_inventory or {}) do
            local inv = entity.get_inventory(stack_pointer.inventory)
            local original_stack = inv and inv[stack_pointer.stack + 1]
            if not (original_stack and original_stack.valid_for_read and original_stack.name == plan.id.name and
                original_stack.quality.name == (plan.id.quality or 'normal')) then goto next_removal end
            local working_stack = clone_item_stack(original_stack)
            if stack_pointer.count then
                working_stack.count = math.min(working_stack.count, 
                                               stack_pointer.count, 
                                               config.MAX_EMPTYING_STACK)
            else
                working_stack.count = 1
            end
            
            if can_player_insert(working_stack, player, at_least_one) then
                working_stack.count = insert_items_to_player(working_stack, player)
                if working_stack.count ~= 0 then
                    
                    original_stack.count = original_stack.count - working_stack.count
                    if stack_pointer.count then
                        stack_pointer.count = stack_pointer.count - working_stack.count
                    else
                        stack_pointer.count = 0
                    end
                    
                    if original_stack.count < 0 then
                        --this is logically impossible, but who the fuck knows
                        paranoidal_debug.print("Ошибка Nanobots: удалено больше предметов, чем было!")
                        return false, plans
                    end 
                    
                    if stack_pointer.count == 0 then
                        table.remove(plan.items.in_inventory, j)
                        if #plan.items.in_inventory == 0 and (plan.items.grid_count or 0) == 0 then
                            table.remove(plans, i)
                        end
                    end
                    
                    return true, plans
                end
            end
            ::next_removal::
        end
    end
    return false, plans
end

--- Attempt to insert an ItemStackDefinition or array of ItemStackDefinition into the entity
--- Spill to the ground at the entity anything that doesn't get inserted
--- @param entity LuaEntity
--- @param item_stacks ItemStackDefinition|ItemStackDefinition[]
--- @return boolean #there was some items inserted or spilled
insert_or_spill_items = function(entity, item_stacks, fallback_surface, fallback_position)
    local new_stacks = {}
    if item_stacks then
        if item_stacks[1] and item_stacks[1].name then
            new_stacks = item_stacks
        elseif item_stacks and item_stacks.name then
            new_stacks = { item_stacks }
        end
        for _, stack in pairs(new_stacks) do
            local quality = stack.quality
            if quality and type(quality) ~= 'string' then quality = quality.name end
            local remainder = {name = stack.name, count = stack.count, health = stack.health, quality = quality,
                ammo = stack.ammo, durability = stack.durability, spoil_percent = stack.spoil_percent,
                tags = stack.tags, custom_description = stack.custom_description}
            if remainder.count > 0 and prototypes.item[remainder.name] then
                if entity and entity.valid then remainder.count = remainder.count - entity.insert(remainder) end
                if remainder.count > 0 then
                    local surface, position = fallback_surface, fallback_position
                    if not surface and entity and entity.valid then
                        if entity.is_player() then
                            surface, position = entity.physical_surface, entity.physical_position
                        else
                            surface, position = entity.surface, entity.position
                        end
                    end
                    if surface and surface.valid and position then
                        surface.spill_item_stack{position = position, stack = remainder, enable_looted = true, allow_belts = false}
                    end
                end
            end
        end
        return new_stacks[1] and new_stacks[1].name and true
    end
end

local function action_surface(data)
    if data.surface_index then return data.surface_index end
    local target = data.entity or data.ghost or data.tile
    if target and target.valid then return target.surface.index end
end

local function find_pending_action(position, surface_index)
    local pending = storage.pending_actions
    if not pending then return end
    local key = position_key(position, surface_index)
    if pending[key] then return pending[key], key end
    -- Old queues used position alone; a still-live target identifies its original surface.
    key = position_key(position)
    local legacy = pending[key]
    if legacy and action_surface(legacy) == surface_index then return legacy, key end
end

insert_pending_action = function(target, data, player)
    local pos, surface_index = target.position, target.surface.index
    if is_pending(pos, surface_index) then return false end
    storage.pending_actions = storage.pending_actions or {}
    data.surface_index, data.position = surface_index, pos
    data.player, data.player_index, data.actor = player, player.index, player.character
    storage.pending_actions[position_key(pos, surface_index)] = data
    return true
end

local action_kind = {
    build_tile = 'build', upgrade_tile = 'upgrade', repair = 'auto', destroy_tree = 'auto', destroy_rock = 'auto',
}
local function sync_flight_listener()
    local flights = storage.nano_upgrade_flights
    script.on_event(defines.events.on_object_destroyed, flights and next(flights) and flight_destroyed or nil)
end

events.on('on_init', sync_flight_listener)
events.on('on_load', sync_flight_listener)

local function close_flight(data, key)
    storage.pending_actions[key] = nil
    if data.flight_id then
        storage.nano_upgrade_flights[data.flight_id] = nil
        storage.nano_upgrade_sources[data.marker_id] = nil
        if not next(storage.nano_upgrade_flights) then
            storage.nano_upgrade_flights, storage.nano_upgrade_sources = nil, nil
            sync_flight_listener()
        end
        if data.marker.valid then data.marker.destroy() end
    end
end

remove_pending_action = function(position, surface_index, player, kind, actor, marker)
    local data, key = find_pending_action(position, surface_index)
    if not data or data.player ~= player or (data.actor and data.actor ~= actor) or data.marker ~= marker or
       (action_kind[data.type] or data.type) ~= kind then return end
    close_flight(data, key)
    return data
end

is_pending = function(position, surface_index)
    local data, key = find_pending_action(position, surface_index)
    if data and not data.flight_id and (data.type == 'upgrade' or data.type == 'upgrade_tile') then
        close_flight(data, key)
        refund_pending(data, surface_index, position)
        return false
    elseif data and data.flight_id then
        local actor, owner = data.actor, data.player
        if not (actor.valid and owner.valid and owner.character == actor and actor.player == owner) then
            -- Body replacement need not raise a death event. Revoke this flight's token before a retry.
            close_flight(data, key)
            refund_pending(data, surface_index, data.position)
            return false
        end
    end
    return data ~= nil
end

-- A source-less impact cannot identify its launch. The *projectile's* unique
-- destruction notification settles only its own record if no valid impact did.
watch_projectile = function(data, target, name)
    local surface, actor = target.surface, data.actor
    if not (actor and actor.valid and actor.surface == surface) then return false end
    local marker = surface.create_entity{name = 'nano-upgrade-source', position = actor.position, force = actor.force}
    if not (marker and marker.valid) then return false end
    marker.destructible = false
    local projectile = create_projectile(name, surface, marker, target.position)
    if not (projectile and projectile.valid) then marker.destroy(); return false end
    data.flight_id, data.marker, data.marker_id = script.register_on_object_destroyed(projectile), marker, marker.unit_number
    -- Retain the old table names and marker prototype for existing upgrade flights.
    local start_listener = not (storage.nano_upgrade_flights and next(storage.nano_upgrade_flights))
    storage.nano_upgrade_flights = storage.nano_upgrade_flights or {}
    storage.nano_upgrade_sources = storage.nano_upgrade_sources or {}
    storage.nano_upgrade_flights[data.flight_id], storage.nano_upgrade_sources[data.marker_id] = data, data
    if start_listener then sync_flight_listener() end
    return true
end

paid_projectile = function(target, player, data, projectile)
    data.player = player
    local pos, surface_index = target.position, target.surface.index
    if insert_pending_action(target, data, player) then
        if watch_projectile(data, target, projectile) then return true end
        remove_pending_action(pos, surface_index, player, action_kind[data.type] or data.type, data.actor)
    end
    refund_pending(data, surface_index, pos)
    return false
end

local function deliver_refund(debt, deleting)
    local item, player = debt.item, debt.player
    local box = debt.payment_box
    if not box and (not prototypes.item[item.name] or (item.quality and not prototypes.quality[item.quality])) then return false end
    local surface, position = debt.surface, debt.position
    if player and player.valid and player.physical_surface.index ~= deleting then
        if box then
            if build_payment.to_player(box, player) then return true end
        else
            item.count = item.count - player.insert(item)
            if item.count == 0 then return true end
        end
        surface, position = player.physical_surface, player.physical_position
    end
    if not (surface and surface.valid and surface.index ~= deleting and position) then
        surface = game.surfaces[1]
        if not (surface and surface.valid and surface.index ~= deleting) then
            surface = nil
            for _, candidate in pairs(game.surfaces) do
                if candidate.valid and candidate.index ~= deleting and (not surface or candidate.index < surface.index) then surface = candidate end
            end
        end
        if surface then
            local force = debt.force
            position = force and force.valid and force.get_spawn_position(surface) or {x = 0, y = 0}
        end
    end
    if surface and surface.valid and surface.index ~= deleting and position then
        if box then return build_payment.to_ground(box, surface, position) end
        -- Credit only items actually present in the returned ground stacks.
        local drops = surface.spill_item_stack{position = position, stack = item, enable_looted = true,
            allow_belts = false, drop_full_stack = true, use_start_position_on_failure = true}
        local received = 0
        for _, drop in ipairs(drops) do
            local stack = drop.valid and drop.stack
            if stack and stack.valid_for_read and stack.name == item.name and stack.quality.name == (item.quality or 'normal') then
                received = received + stack.count
            end
        end
        item.count = math.max(0, item.count - received)
        if item.count == 0 then return true end
    end
    return false
end

refund_pending = function(data, surface_index, position, deleting)
    local item = data.item
    if not (item and item.name and item.count and item.count > 0) then return end
    data.item = nil -- claim exactly once before inventory/world calls
    if item.quality and type(item.quality) ~= 'string' then item.quality = item.quality.name end
    local owner = data.player
    local debt = {item = item, payment_box = data.payment_box, player = owner, force = owner and owner.valid and owner.force or nil,
                  surface = surface_index and game.surfaces[surface_index], position = position}
    data.payment_box = nil
    -- Persist the receipt before the first engine call. Even a failed adapter call
    -- cannot silently discard the part of the payment that is still outstanding.
    storage.nano_refunds = storage.nano_refunds or {}
    local debts = storage.nano_refunds
    local i = #debts + 1
    debts[i] = debt
    if deliver_refund(debt, deleting) then
        table.remove(debts, i)
        if #debts == 0 then storage.nano_refunds = nil end
    end
end

events.on({defines.events.on_player_joined_game, defines.events.on_player_respawned, defines.events.on_player_main_inventory_changed}, function(event)
    local debts = storage.nano_refunds
    if not debts then return end
    local owner = game.get_player(event.player_index)
    for i = #debts, 1, -1 do
        local debt = debts[i]
        if (debt.player == owner or not (debt.player and debt.player.valid)) and deliver_refund(debt) then table.remove(debts, i) end
    end
    if #debts == 0 then storage.nano_refunds = nil end
end)

local function settle_destroyed_flight(data)
    local key = position_key(data.position, data.surface_index)
    if storage.pending_actions[key] ~= data then return end
    close_flight(data, key)
    refund_pending(data, data.surface_index, data.position)
end

flight_destroyed = function(event)
    local flights = storage.nano_upgrade_flights
    local data = flights and flights[event.registration_number]
    if data then
        local ok, err = pcall(settle_destroyed_flight, data)
        if not ok then events.report_error(err) end
    end
end

-- A vanished launch owner/world may never deliver an impact callback. Settle once on retirement.
local function retire_actions(event)
    for key, data in pairs(storage.pending_actions or {}) do
        local owner = data.player
        local owner_index = data.player_index or (owner and owner.valid and owner.index)
        local surface_index = action_surface(data)
        if (event.player_index and owner_index == event.player_index) or
           (event.surface_index and surface_index == event.surface_index) then
            local position = data.position
            if not position then
                local x, y = key:match('^([^,]+),([^,]+)$')
                if x and y then position = {x = tonumber(x), y = tonumber(y)} end
            end
            close_flight(data, key)
            refund_pending(data, surface_index, position, event.surface_index)
        end
    end
end
events.on({defines.events.on_player_died, defines.events.on_player_removed, defines.events.on_pre_surface_deleted, defines.events.on_pre_surface_cleared}, retire_actions)

-- Pre-token upgrade launches have no trustworthy target snapshot. Return the recorded payment;
-- their old character-sourced impacts cannot complete a new marker-sourced launch.
events.on('on_configuration_changed', function()
    for key, data in pairs(storage.pending_actions or {}) do
        if not data.flight_id and (data.type == 'upgrade' or data.type == 'upgrade_tile') then
            local target = data.entity or data.ghost
            local position = data.position or (target and target.valid and target.position)
            close_flight(data, key)
            refund_pending(data, action_surface(data), position)
        end
    end
end)

-- Cancel + mark with an identical target is still a new order. Keep the queue row
-- until the old projectile arrives so it cannot complete a later order.
events.on({defines.events.on_cancelled_upgrade, defines.events.on_marked_for_upgrade}, function(event)
    local entity = event.entity
    if not entity.valid then return end
    local data = find_pending_action(entity.position, entity.surface.index)
    if data and data.type == 'upgrade' and data.entity == entity then data.cancelled = true end
end)

-- Copies a given item stack to an ItemStackDefinition for non-referential use.
--- @param item_stack ItemStackIdentification the stack to copy from
--- @return ItemStackDefinition
clone_item_stack = function(item_stack)
    local quality = item_stack.quality
    local cloned_stack =  { name = item_stack.name,
                            count = item_stack.count,
                            quality = type(quality) == 'string' and quality or (quality and quality.name),
                            health = item_stack.health,
                            spoil_percent = item_stack.spoil_percent or nil }
                    
    if item_stack.is_tool then
        cloned_stack.durability = item_stack.durability
        cloned_stack.is_tool = true
    end
    
    if item_stack.is_ammo then
        cloned_stack.ammo = item_stack.ammo
        cloned_stack.is_ammo = true
    end
    
    if item_stack.is_item_with_tags then
        cloned_stack.tags = item_stack.tags
        cloned_stack.custom_description = item_stack.custom_description
        cloned_stack.is_item_with_tags = true
    end
    
    --...and hopefully this doesn't make it not accept it as an ItemStackDefinition...
    
    return cloned_stack
    
end

-- Copies all given item stacks to ItemStackDefinitions for non-referential use.
-- Preserves order.
--- @param item_stacks ItemStackIdentification[] the stacks to copy from
--- @return ItemStackDefinition[] the copied stacks
clone_item_stacks = function(item_stacks)
    local cloned = {}
    for index, stack in pairs(item_stacks) do
        cloned[index] = clone_item_stack(stack)
    end
    return cloned
end

-- Changes all of the item stacks given to have the given quality. (Does not copy, so passed table may be changed.)
--- @param item_stacks ItemStackIdentification[] the stacks to make quality
--- @param quality QualityID the quality 
--- @return ItemStackIdentification[] the same stacks, with the given quality.
make_items_quality = function(item_stacks, quality)
    -- ItemStackDefinition.quality is a name, unlike the QualityID accepted by a count query.
    local name = type(quality) == 'string' and quality or (quality and quality.name)
    for _, stack in pairs(item_stacks) do
        stack.quality = name
    end
    return item_stacks
end

--- Create a projectile from source to target
--- @param name string the name of the projectile
--- @param surface LuaSurface the surface to create the projectile on
--- @param source MapPosition|LuaEntity position table to start at
--- @param target MapPosition|LuaEntity the entity or position to target
--- @param data_entity LuaEntity the entity to be passed in to the projectile-hit event (through minor abuse of the engine)
--- @return LuaEntity the projectile created
create_projectile = function(name, surface, source, target, speed)
    speed = speed or .4
    local force = source.force or target.force or 'player'
    local position = source.position or source
    if config.DEBUG then
        game.print("Создание снаряда")
    end
    return surface.create_entity { name = name, force = force, position = position, source = source, target = target, speed = speed }
end