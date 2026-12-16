local blacklisted_names = require "script.roboport.blacklist"
local utility_constants = require "script.roboport.utility-constants"

local STACK_SIZE_MULTIPLIER = 50
local FACTORY_HIDDEN_CONSTRUCTION_ROBOT = "factory-hidden-construction-robot"
local TARGET_NUMBER_OF_ROBOTS_IN_NETWORK = 200

-- Derived lists: idle factories without this upgrade never enter the three roboport jobs.
local roboports, requesters, request_groups = {}, {}, {}
local exterior_chests, exterior_units = {}, {}
local unbound_jobs
-- Reinserting an ID > 1024 changes pairs order on the host but not on a joining peer.
-- Sort only changed buckets, never a saved job or an in-flight queue.
local ordered = {}
local function members(bucket)
    if not ordered[bucket] then
        local list = {}
        for _, factory in pairs(bucket) do list[#list + 1] = factory end
        table.sort(list, function(a, b) return a.id < b.id end)
        ordered[bucket] = list
    end
    return ipairs(ordered[bucket])
end

local function index_member(bucket, id, factory)
    if bucket[id] ~= factory then
        bucket[id], ordered[bucket] = factory, nil
    end
end

local function request_group(id)
    local phase = id % 4
    local bucket = request_groups[phase]
    if not bucket then bucket = {}; request_groups[phase] = bucket end
    return bucket
end

-- Recognition belongs to the physical helpers, even when two saved rooms claim one ID.
local function index_exterior_chests(factory, upgrade)
    local units = exterior_units[factory]
    if units then
        for _, unit in ipairs(units) do
            local count = exterior_chests[unit] - 1
            exterior_chests[unit] = count > 0 and count or nil
        end
        exterior_units[factory] = nil
    end
    if not upgrade then return end
    units = nil
    for _, chest in pairs {upgrade.requester, upgrade.ejector} do
        local unit = chest.valid and chest.unit_number
        if unit then
            units = units or {}
            units[#units + 1] = unit
            exterior_chests[unit] = (exterior_chests[unit] or 0) + 1
        end
    end
    exterior_units[factory] = units
end

function factorissimo.is_roboport_exterior_chest(entity)
    return exterior_chests[entity.unit_number] ~= nil
end

function factorissimo.index_roboport_factory(factory, remove)
    local id = factory.id
    if not id then return end
    local upgrade = not remove and factory.roboport_upgrade
    index_exterior_chests(factory, factory.built and upgrade)
    -- Jobs resolve through storage.factories[id]. A fallback key is not a delivery address.
    if remove then
        if roboports[id] ~= factory then return end
    elseif storage.factories[id] ~= factory then
        if upgrade and upgrade.request_job and storage.factory_construction_queue then
            -- The same stale job can have several claimants. A rebuild and an
            -- incremental update must not choose different last writers.
            unbound_jobs = unbound_jobs or {}
            local job = upgrade.request_job
            local owners = unbound_jobs[job]
            if not owners then owners = {}; unbound_jobs[job] = owners end
            owners[upgrade] = true
        end
        return
    end
    index_member(roboports, id, upgrade and factory or nil)
    -- A built room must remain discoverable even if the saved requester is missing.
    local exterior = upgrade and factory.built and factory or nil
    index_member(requesters, id, exterior)
    index_member(request_group(id), id, exterior)
end
function factorissimo.index_roboport_factories()
    roboports, requesters, request_groups = {}, {}, {}
    exterior_chests, exterior_units, ordered = {}, {}, {}
    unbound_jobs = nil
    for _, factory in pairs(storage.factories or {}) do factorissimo.index_roboport_factory(factory) end
end

local function get_tilebox(bounding_box)
    local left_top = bounding_box.left_top
    local right_bottom = bounding_box.right_bottom
    -- expand the bounding_box to the nearest integer
    left_top.x = math.floor(left_top.x)
    left_top.y = math.floor(left_top.y)
    right_bottom.x = math.ceil(right_bottom.x)
    right_bottom.y = math.ceil(right_bottom.y)

    local positions = {}

    local i = 1
    for y = left_top.y, right_bottom.y - 1 do
        for x = left_top.x, right_bottom.x - 1 do
            positions[i] = {x = x, y = y}
            i = i + 1
        end
    end

    return positions
end

-- position is expected to have a .5 decimal
local function get_piece(position, center)
    if position.x > center.x then
        return position.y < center.y and "back_right" or "front_right"
    else
        return position.y < center.y and "back_left" or "front_left"
    end
end

local function is_back_piece(piece)
    return piece == "back_left" or piece == "back_right"
end

local function get_manhattan_distance(position, center)
    local delta_x = position.x - center.x
    local delta_y = position.y - center.y

    return math.abs(delta_x) + math.abs(delta_y)
end

local function get_build_sound_path(selection_box)
    local area = (selection_box.right_bottom.x - selection_box.left_top.x) * (selection_box.right_bottom.y - selection_box.left_top.y)

    if area < utility_constants.small_area_size then return "utility/build_animated_small" end
    if area < utility_constants.medium_area_size then return "utility/build_animated_medium" end
    if area < utility_constants.large_area_size then return "utility/build_animated_large" end

    return "utility/build_animated_huge"
end

local function start_construction_animation(top_animation, bottom_animation)
    if not top_animation.valid or not bottom_animation.valid then return end
    local offset = -(game.tick * 0.5) % 32
    top_animation.visible = true
    bottom_animation.visible = true
    top_animation.animation_speed = 1
    bottom_animation.animation_speed = 1
    top_animation.animation_offset = offset
    bottom_animation.animation_offset = offset
end

local function pause_construction_animation(top_animation, bottom_animation)
    if not top_animation.valid or not bottom_animation.valid then return end
    top_animation.animation_speed = 0
    bottom_animation.animation_speed = 0
    top_animation.animation_offset = 15
    bottom_animation.animation_offset = 15
end

local function unpause_construction_animation(top_animation, bottom_animation)
    if not top_animation.valid or not bottom_animation.valid then return end
    local offset = -(game.tick * 0.5) % 32 + 16
    top_animation.animation_speed = 1
    bottom_animation.animation_speed = 1
    top_animation.animation_offset = offset
    bottom_animation.animation_offset = offset
end

-- Single-pair keys stay registered for calls scheduled by older versions of the mod.
factorissimo.register_delayed_function("start_construction_animation", start_construction_animation)
factorissimo.register_delayed_function("pause_construction_animation", pause_construction_animation)
factorissimo.register_delayed_function("unpause_construction_animation", unpause_construction_animation)
factorissimo.register_delayed_function("destroy_entity", function(entity) if entity.valid then entity.destroy() end end)

-- One call per group of tiles with the same timing: `animations` is a flat list top1, bottom1, top2, bottom2, ...
local function for_each_pair(f)
    return function(animations)
        for i = 1, #animations, 2 do f(animations[i], animations[i + 1]) end
    end
end
factorissimo.register_delayed_function("start_construction_animations", for_each_pair(start_construction_animation))
factorissimo.register_delayed_function("pause_construction_animations", for_each_pair(pause_construction_animation))
factorissimo.register_delayed_function("unpause_construction_animations", for_each_pair(unpause_construction_animation))

local TICKS_PER_FRAME = 2
local FRAMES_BETWEEN_BUILDING = 8 * 2
local FRAMES_BETWEEN_REMOVING = 4

local function request_platform_animation_for(entity)
    if blacklisted_names[entity.name] then return end

    local surface = entity.surface

    surface.play_sound {
        path = get_build_sound_path(entity.selection_box),
        position = entity.position,
    }

    local tilebox, center = get_tilebox(entity.bounding_box), entity.position
    local largest_manhattan_distance = 0
    for _, position in ipairs(tilebox) do
        position.x, position.y = position.x + 0.5, position.y + 0.5
        position.manhattan_distance = get_manhattan_distance(position, center)

        if position.manhattan_distance > largest_manhattan_distance then
            largest_manhattan_distance = position.manhattan_distance
        end
    end

    local remove_scaffold_delay = (largest_manhattan_distance + 4) * FRAMES_BETWEEN_BUILDING
    local top_render_layer = entity.type == "cargo-landing-pad" and "above-inserters" or "higher-object-above"

    local groups = {} -- manhattan distance -> flat list of animations
    for _, position in ipairs(tilebox) do
        local piece = get_piece(position, center)
        local distance = position.manhattan_distance
        position.manhattan_distance = nil
        local down_base = 1 + distance * FRAMES_BETWEEN_REMOVING + remove_scaffold_delay
        local time_to_live = down_base + 16 * TICKS_PER_FRAME

        local top_animation = rendering.draw_animation {
            target = position,
            surface = surface,
            animation = "platform_entity_build_animations-" .. piece .. "-top",
            time_to_live = time_to_live,
            animation_offset = 0,
            animation_speed = 0,
            render_layer = top_render_layer,
            visible = false,
        }

        local bottom_animation = rendering.draw_animation {
            target = position,
            surface = surface,
            animation = "platform_entity_build_animations-" .. piece .. "-body",
            time_to_live = time_to_live,
            animation_offset = 0,
            animation_speed = 0,
            render_layer = is_back_piece(piece) and "lower-object-above-shadow" or "object",
            visible = false,
        }

        local group = groups[distance]
        if not group then
            group = {}
            groups[distance] = group
        end
        group[#group + 1] = top_animation
        group[#group + 1] = bottom_animation
    end

    for distance, animations in pairs(groups) do
        local up_base = 1 + distance * FRAMES_BETWEEN_BUILDING
        local down_base = 1 + distance * FRAMES_BETWEEN_REMOVING + remove_scaffold_delay
        factorissimo.execute_later("start_construction_animations", up_base, animations)
        factorissimo.execute_later("pause_construction_animations", up_base + 15 * TICKS_PER_FRAME, animations)
        factorissimo.execute_later("unpause_construction_animations", down_base, animations)
    end
end

local function needed_inside(keep, stack)
    local grades = keep[stack.name]
    return grades and grades[stack.quality.name]
end

local function cancel_ejection(upgrade)
    local proxy = upgrade.ejection_proxy
    if proxy and proxy.valid and not proxy.destroy() and proxy.valid then return false end
    upgrade.ejection_proxy = nil
    return true
end

local function return_to_storage(upgrade, stock, slot)
    if slot.valid_for_read then stock.transfer_from_stack(slot) end
    upgrade.return_ejection = slot.valid_for_read or nil
    -- Only the unmoved part still belongs to this slot. A pickup leaves no stock to credit.
    if upgrade.return_ejection then return slot end
end

local function has_storage_route(networks, stack)
    for _, network in ipairs(networks) do
        if network.all_construction_robots > 0 and network.select_drop_point {stack = stack, members = "storage"} then
            return true
        end
    end
    return false
end

local function request_ejection(upgrade, slot)
    local ejector = upgrade.ejector
    upgrade.ejection_proxy = ejector.surface.create_entity {
        name = "item-request-proxy", position = ejector.position, target = ejector,
        force = ejector.force_index, modules = {}, removal_plan = {{
            id = {name = slot.name, quality = slot.quality.name},
            items = {in_inventory = {{inventory = defines.inventory.chest, stack = 0, count = slot.count}}},
        }},
    }
    if upgrade.ejection_proxy then upgrade.return_ejection = nil; return true end
    return false
end

local function eject_unneeded_items(factory, keep)
    local upgrade = factory.roboport_upgrade
    local chest, ejector = upgrade.storage, upgrade.ejector
    if not (chest and chest.valid and ejector and ejector.valid) then return end
    local stock = chest.get_inventory(defines.inventory.chest)
    local output = ejector.get_inventory(defines.inventory.chest)
    local slot = output[1]
    local proxy, returning = upgrade.ejection_proxy
    if slot.valid_for_read then
        local needed = needed_inside(keep, slot)
        if not (needed or upgrade.return_ejection or (proxy and not proxy.valid)) then return end
        -- Cancel only our order. A robot that already picked up the stack keeps its cargo.
        if not cancel_ejection(upgrade) then return end
        returning = return_to_storage(upgrade, stock, slot)
        if not returning then return end
        if not needed then
            -- Demand vanished again while the return was blocked. The slot is already outside.
            if slot.prototype.type ~= "repair-tool" then
                local networks = ejector.surface.find_logistic_networks_by_construction_area(ejector.position, factory.force)
                if has_storage_route(networks, slot) and request_ejection(upgrade, slot) then return end
            end
            return nil, returning
        end
    else
        if proxy and not cancel_ejection(upgrade) then return end
        upgrade.return_ejection = nil
    end
    -- The shortage calculation needs these counts anyway. If everything is
    -- reserved or a repair tool, skip both the route lookup and the slot walk.
    local contents = stock.get_contents()
    local surplus = false
    for _, item in ipairs(contents) do
        local grades = keep[item.name]
        if not (grades and grades[item.quality]) and prototypes.item[item.name].type ~= "repair-tool" then
            surplus = true
            break
        end
    end
    if not surplus then return contents, returning end
    local networks = ejector.surface.find_logistic_networks_by_construction_area(ejector.position, factory.force)
    if #networks == 0 then return contents, returning end
    local limit = #stock
    if returning and stock.supports_bar() then limit = math.min(limit, stock.get_bar() - 1) end
    for i = 1, limit do
        local stack = stock[i]
        if stack.valid_for_read and not needed_inside(keep, stack) and stack.prototype.type ~= "repair-tool"
            and has_storage_route(networks, stack) then
            if returning then
                -- The sole exit holds a needed stack, and surplus occupies its place inside.
                -- Exchange real stacks, never reconstruct their quality, tags or durability.
                if slot.swap_stack(stack) then
                    if request_ejection(upgrade, slot) then return end
                    slot.swap_stack(stack) -- If rollback fails, the new occupant is the pending return.
                    return nil, slot
                end
            elseif output.transfer_from_stack(stack) > 0 then
                if not request_ejection(upgrade, slot) then return nil, return_to_storage(upgrade, stock, slot) end
                return -- Stock changed; recalculate after the transfer or rollback.
            end
        end
    end
    return contents, returning
end

-- ensure we are actually in a factory floor. prevent contraband construction robots from being created
factorissimo.on_event(defines.events.on_script_trigger_effect, function(event)
    if event.effect_id ~= "factory-hidden-construction-robot-created" then return end
    local construction_robot = event.target_entity
    if not (construction_robot and construction_robot.valid and construction_robot.name == FACTORY_HIDDEN_CONSTRUCTION_ROBOT) then return end
    if not storage.surface_factories[construction_robot.surface_index] then
        factorissimo.execute_later("destroy_entity", 1, construction_robot)
    end
end)

local function destroy_robot_if_empty_inventory(robot)
    if not robot.valid then return end
    if robot.get_inventory(defines.inventory.robot_cargo).is_empty() and robot.get_inventory(defines.inventory.robot_repair).is_empty() then
        robot.destroy()
    end
end
factorissimo.register_delayed_function("destroy_robot_if_empty_inventory", destroy_robot_if_empty_inventory)

factorissimo.on_event(defines.events.on_robot_built_entity, function(event)
    local robot = event.robot
    if not (robot and robot.valid and robot.name == FACTORY_HIDDEN_CONSTRUCTION_ROBOT) then return end
    local entity = event.entity
    if not entity.valid then return end
    request_platform_animation_for(event.entity)
    factorissimo.execute_later("destroy_robot_if_empty_inventory", 1, robot)
end)

-- ensure the hidden roboport is always filled to TARGET_NUMBER_OF_ROBOTS_IN_NETWORK bots in network.
local function ensure_target_number_of_robots(factory)
    local roboport_upgrade = factory.roboport_upgrade
    if not roboport_upgrade then return end
    local hidden_roboport = roboport_upgrade.hidden_roboport
    if not hidden_roboport or not hidden_roboport.valid or hidden_roboport.force ~= factory.force then return end
    local network = hidden_roboport.logistic_network
    if not network then return end
    local missing = TARGET_NUMBER_OF_ROBOTS_IN_NETWORK - network.all_construction_robots
    if missing == 0 then return end
    local robot_inventory = hidden_roboport.get_inventory(defines.inventory.roboport_robot)
    if not robot_inventory then return end

    if missing > 0 then
        robot_inventory.insert {name = FACTORY_HIDDEN_CONSTRUCTION_ROBOT, count = missing}
    else
        -- Do not clear the inventory: ordinary robots placed here by another script are not ours.
        robot_inventory.remove {name = FACTORY_HIDDEN_CONSTRUCTION_ROBOT, count = -missing}
    end
end

factorissimo.on_nth_tick(367, function()
    for _, factory in members(roboports) do
        -- A force reset leaves the equipment and its contents in place, not the robot grant.
        local force = factory.force
        local tech = force and force.valid and force.technologies["factory-interior-upgrade-roboport"]
        if tech and tech.researched then ensure_target_number_of_robots(factory) end
    end
end)

-- Check the binding on both repair paths: first use after load and an explicit
-- rebuild (including configuration changes). Packed rooms have no exterior.
local function may_restore(factory, upgrade)
    local force = factory.force
    if factory.built then
        local hull = factory.building
        if not (hull and hull.valid and hull.force == force and hull.surface == factory.outside_surface) then return false end
        local p = hull.position
        if p.x ~= factory.outside_x or p.y ~= factory.outside_y then return false end
    end
    for _, helper in pairs {upgrade.requester, upgrade.ejector, upgrade.storage, upgrade.roboport, upgrade.hidden_roboport} do
        if helper.valid and helper.force ~= force then return false end
    end
    return true
end

local destroy_all_item_request_proxies
factorissimo.build_roboport_upgrade = function(factory)
    if not (factory.inside_surface and factory.inside_surface.valid) then return end
    local force = factory.force
    if not (force and force.valid) then return end
    local tech = force.technologies["factory-interior-upgrade-roboport"]
    local previous = factory.roboport_upgrade
    if not (tech and tech.researched) or factory.removing or (previous and not may_restore(factory, previous)) then
        factorissimo.stop_factory_requests(factory)
        return
    end

    local requester = previous and previous.requester and previous.requester.valid and previous.requester
    local roboport = previous and previous.roboport and previous.roboport.valid and previous.roboport
    local storage = previous and previous.storage and previous.storage.valid and previous.storage
    local ejector = previous and previous.ejector and previous.ejector.valid and previous.ejector
    local hidden_roboport = previous and previous.hidden_roboport and previous.hidden_roboport.valid and previous.hidden_roboport

    if factory.built and factory.building and factory.building.valid and factory.outside_surface and factory.outside_surface.valid then
        requester = requester or factory.outside_surface.create_entity {
            name = factory.layout.outside_requester_chest or ("factory-requester-chest-" .. factory.building.name),
            position = factory.building.position,
            force = factory.force,
            quality = factory.quality,
        }

        ejector = ejector or factory.outside_surface.create_entity {
            name = factory.layout.outside_ejector_chest or ("factory-eject-chest-" .. factory.building.name),
            position = factory.building.position,
            force = factory.force,
            quality = factory.quality,
        }
    else
        requester = nil
        ejector = nil
    end
    roboport = roboport or factory.inside_surface.create_entity {
        name = "factory-construction-roboport",
        position = {-factory.layout.inside_energy_x + factory.inside_x, factory.layout.inside_energy_y + factory.inside_y},
        force = factory.force,
        quality = factory.quality,
    }
    if roboport then roboport.backer_name = "" end

    hidden_roboport = hidden_roboport or roboport and factory.inside_surface.create_entity {
        name = "factory-hidden-construction-roboport",
        position = roboport.position,
        force = factory.force,
    }
    if hidden_roboport then hidden_roboport.backer_name = "" end

    storage = storage or factory.inside_surface.create_entity {
        name = "factory-construction-chest",
        position = {-factory.layout.overlays.inside_x + factory.inside_x, factory.layout.overlays.inside_y + factory.inside_y},
        force = factory.force,
        quality = factory.quality,
    }

    for _, entity in pairs {roboport, storage, requester, ejector, hidden_roboport} do
        entity.destructible = false
        entity.minable_flag = false -- Factorio 2.1: LuaEntity::minable is read-only
        entity.rotatable = false
    end

    -- The queue and the upgrade must still refer to the very same job after a repair.
    -- Its marks belong to the room, not to the replaced helper. Publication rechecks them.
    local upgrade = previous or {item_request_proxies = {}}
    if requester ~= upgrade.requester and next(upgrade.item_request_proxies or {}) then
        -- A proxy targets a specific chest, not a room. Never reuse it for a replacement.
        destroy_all_item_request_proxies(upgrade)
    end
    upgrade.roboport, upgrade.storage, upgrade.hidden_roboport = roboport, storage, hidden_roboport
    upgrade.requester, upgrade.ejector = requester, ejector
    factory.roboport_upgrade = upgrade
    local job = upgrade.request_job
    if job and (job.id ~= factory.id or job.force_index ~= force.index) then
        factorissimo.stop_factory_requests(factory) -- never resume another owner's work
    end
    factorissimo.index_roboport_factory(factory)
    if not (roboport and hidden_roboport and storage) or (factory.built and not (requester and ejector)) then
        factorissimo.stop_factory_requests(factory)
        factorissimo.retry_infrastructure(factory)
        return
    end
    ensure_target_number_of_robots(factory)
    return true
end

-- A partial spill pays only the observed count. The old chest stays detached
-- from the factory and retains any unpaid stacks until a later attempt.
local function empty_exterior_chest(chest, delay)
    if not chest.valid then return end
    local inventory = chest.get_inventory(defines.inventory.chest)
    for i = 1, #inventory do
        local stack = inventory[i]
        if stack.valid_for_read then
            local before, paid = stack.count, 0
            local dropped = chest.surface.spill_item_stack {
                position = chest.position, stack = stack, enable_looted = true,
                force = chest.force_index, allow_belts = false, use_start_position_on_failure = true,
            }
            for _, ground in ipairs(dropped) do
                if ground.valid and ground.stack.valid_for_read then paid = paid + ground.stack.count end
            end
            if paid >= before then stack.clear() elseif paid > 0 then stack.count = before - paid end
        end
    end
    if inventory.is_empty() and chest.destroy() then return end
    local wait = math.min(3600, (delay or 15) * 2)
    factorissimo.execute_later("factory_return_chest", wait, chest, wait)
end
factorissimo.register_delayed_function("factory_return_chest", empty_exterior_chest)

factorissimo.cleanup_factory_roboport_exterior_chest = function(factory)
    if not factory.roboport_upgrade then return end
    if requesters[factory.id] == factory then
        index_member(requesters, factory.id, nil)
        index_member(request_group(factory.id), factory.id, nil)
    end
    index_exterior_chests(factory)
    factorissimo.stop_factory_requests(factory)
    local ejection = factory.roboport_upgrade.ejection_proxy
    if ejection and ejection.valid then ejection.destroy() end
    factory.roboport_upgrade.ejection_proxy = nil
    factory.roboport_upgrade.return_ejection = nil

    local requester = factory.roboport_upgrade and factory.roboport_upgrade.requester and factory.roboport_upgrade.requester.valid and factory.roboport_upgrade.requester
    local ejector = factory.roboport_upgrade and factory.roboport_upgrade.ejector and factory.roboport_upgrade.ejector.valid and factory.roboport_upgrade.ejector

    factory.roboport_upgrade.requester, factory.roboport_upgrade.ejector = nil, nil
    if requester then empty_exterior_chest(requester) end
    if ejector then empty_exterior_chest(ejector) end
end

-- Paranoidal: construction requests are found on the factory floor itself. Upstream read them from the
-- alerts of the first connected player of the force, so the upgrade only worked while someone was online
-- and in multiplayer depended on the alerts of an arbitrary player.
-- Counted: ghosts, tile ghosts and item request proxies still waiting for a robot (registered for
-- construction, no robot dispatched yet) and entities marked for upgrade still waiting for a robot.
-- Damaged entities cannot be found without walking every entity, so instead of answering a "not enough
-- repair packs" alert the construction chest keeps a small stock of repair packs.
local CONSTRUCTION_TARGET_TYPES = {"entity-ghost", "tile-ghost", "item-request-proxy"}
local REPAIR_PACK = "repair-pack"
local REPAIR_PACK_STOCK = 5

local function tally(items, name, quality, count)
    local grades = items[name]
    if not grades then grades = {}; items[name] = grades end
    grades[quality] = (grades[quality] or 0) + count
end

-- A waiting item is also reserved: classify it once for both ledgers.
local function add_item(retain, requests, item, default_quality)
    if not item or not (retain or requests) then return end
    local name = item.name
    -- Packed factories are not requested: their ghosts already request the plain factory item.
    if name:find("%-instantiated$") and has_layout(name) then return end
    local quality, count = item.quality or default_quality, item.count or 1
    if type(quality) ~= "string" then quality = quality.name end
    if retain then tally(retain, name, quality, count) end
    if requests then tally(requests, name, quality, count) end
end

-- Only the first placement item is used by construction robots. Cache immutable
-- prototype data for this Lua state, never the grade or assignment of a live target.
-- A tile and an entity can share a name; false means there is no placement item.
local entity_items, tile_items = {}, {}
local function placement_item(cache, prototype, name)
    local item = cache[name]
    if item == nil then
        local choices = prototype.items_to_place_this
        item = choices and choices[1] or false
        cache[name] = item
    end
    return item
end

-- Publication-local identities, never a record of what a robot was doing last tick.
local function remember_target(index, unit, value)
    if unit then
        index = index or {}
        index[unit] = value
    end
    return index
end

--- Return both shortages to serve and grades to retain. A robot dispatched to a job may not have
--- collected the item yet: that job stops importing but must not cause the item to be ejected.
local function get_construction_requests(factory, retain)
    local surface = factory.inside_surface
    local area = factorissimo.factory_interior_area(factory)
    local force = factory.force
    local requests_by_itemname, dispatched, partial = {}

    for _, target in pairs(surface.find_entities_filtered {area = area, type = CONSTRUCTION_TARGET_TYPES, force = force}) do
        local waiting = target.is_registered_for_construction()
        if not waiting then dispatched = remember_target(dispatched, target.unit_number, target) end
        local kind = target.type
        if kind == "item-request-proxy" then
            local items = target.item_requests
            for _, item in pairs(items) do
                add_item(retain, waiting and requests_by_itemname, item, "normal")
            end
            -- A partly served proxy stays registered until all its lines have robots.
            if waiting and (#items > 1 or (items[1] and items[1].count > 1)) then
                partial = remember_target(partial, target.unit_number, {target = target, items = items})
            end
        elseif waiting or retain then
            local prototype, quality = target.ghost_prototype, target.quality.name
            local item = placement_item(kind == "tile-ghost" and tile_items or entity_items, prototype, prototype.name)
            add_item(retain, waiting and requests_by_itemname, item, quality)
        end
    end

    if prototypes.item[REPAIR_PACK] then
        local by_quality = requests_by_itemname[REPAIR_PACK] or {}
        requests_by_itemname[REPAIR_PACK] = by_quality
        by_quality.normal = math.max(by_quality.normal or 0, REPAIR_PACK_STOCK)
    end

    return requests_by_itemname, dispatched, partial
end

local create_or_remove_item_request_proxies -- function stub

-- item_request_proxies: item name -> quality name -> item-request-proxy entity.
-- The engine removes a proxy by itself once everything was delivered, so entries may be invalid.
destroy_all_item_request_proxies = function(roboport_upgrade)
    for _, by_quality in pairs(roboport_upgrade.item_request_proxies) do
        if type(by_quality) == "table" then
            for _, proxy in pairs(by_quality) do
                if proxy.valid then proxy.destroy() end
            end
        elseif by_quality.valid then -- a proxy stored by a very old version
            by_quality.destroy()
        end
    end
    roboport_upgrade.item_request_proxies = {}
end

local function can_request(factory)
    if factory.inactive or not factory.built or not factory.layout or factory.removing then return false end
    if not (factory.building and factory.building.valid and factory.roboport_upgrade) then return false end
    local inside, outside = factory.inside_surface, factory.outside_surface
    if not (inside and inside.valid and outside and outside.valid) then return false end
    local force, upgrade = factory.force, factory.roboport_upgrade
    local tech = force and force.valid and force.technologies["factory-interior-upgrade-roboport"]
    if not (tech and tech.researched) then return false end
    -- Read live ownership by index instead of requesting a LuaForce for each helper.
    local owner = force.index
    if factory.building.force_index ~= owner then return false end
    if upgrade.requester and upgrade.requester.valid and upgrade.requester.force_index == owner
        and upgrade.ejector and upgrade.ejector.valid and upgrade.ejector.force_index == owner
        and upgrade.storage and upgrade.storage.valid and upgrade.storage.force_index == owner
        and upgrade.roboport and upgrade.roboport.valid and upgrade.roboport.force_index == owner
        and upgrade.hidden_roboport and upgrade.hidden_roboport.valid and upgrade.hidden_roboport.force_index == owner then
        return true
    end

    -- Plain loads do not run builders. Repair on first writable use, respecting backoff.
    if factory.repair_scheduled then return false end
    return factorissimo.build_roboport_upgrade(factory)
end

local function cancel_requests(upgrade)
    upgrade.request_job = nil
    if next(upgrade.item_request_proxies or {}) then destroy_all_item_request_proxies(upgrade) end
    -- Cancel only our removal order. A waiting stack stays physical until reactivation.
    -- If destruction was refused retain the handle for the next cancellation attempt.
    if upgrade.ejection_proxy and cancel_ejection(upgrade) then upgrade.return_ejection = true end
end

function factorissimo.stop_factory_requests(factory)
    if factory.roboport_upgrade then cancel_requests(factory.roboport_upgrade) end
end

-- Older marks without a fresh queue probe: include networks covering the actual
-- targets, even if they don't cover the centre. Inspect each network once per job.
local function assigned_upgrades(factory, entries, first, last)
    local assigned, seen, in_room = nil, {}, {}
    local surface, force = factory.inside_surface, factory.force
    local index, owner = surface.index, force.index
    local find_networks = surface.find_logistic_networks_by_construction_area
    -- In overlapping coverage the same pair can alternate for hundreds of positions.
    -- Keep both handles only for this read-only scan. Still discover every network in order.
    local previous, other
    local function scan(network)
        if network == previous or network == other or not (network and network.valid) then return end
        other, previous = previous, network
        local id = network.network_id
        if seen[id] then return end
        seen[id] = true
        for _, robot in ipairs(network.construction_robots) do
            for _, order in ipairs(robot.robot_order_queue) do
                if order.type == defines.robot_order_type.upgrade then
                    local entity, item = order.target, order.item_to_place
                    local unit = item and entity and entity.valid and entity.unit_number
                    if unit then
                        assigned = assigned or {}
                        assigned[unit] = item
                    end
                end
            end
        end
    end
    scan(factory.roboport_upgrade.hidden_roboport.logistic_network)
    for i = first, last do
        local e = entries[i].entity
        if e and e.valid and e.surface_index == index and e.force_index == owner then
            local position = e.position
            -- Even a moved mark can reveal a network serving another target.
            for _, network in ipairs(find_networks(position, force)) do scan(network) end
            in_room[i] = remote_api.find_surrounding_factory_by_surface_index(index, position) == factory
        else
            in_room[i] = false
        end
    end
    return assigned, in_room
end

local function carries_placement(carried, item, quality)
    if not item then return false end
    quality = item.quality or quality
    if type(quality) ~= "string" then quality = quality.name end
    return item.name == carried.name and quality == carried.quality and (item.count or 1) <= carried.count
end

local function publish_requests(factory, upgrades, recheck, assigned, in_room)
    local retain = {}
    local requests, dispatched, partial = get_construction_requests(factory, retain)
    local index, owner
    if upgrades[1] then index, owner = factory.inside_surface.index, factory.force.index end
    -- Only reuse this publication's position checks. No world writes or callbacks
    -- intervene; the order, upgrade target and quality still have to match now.
    for i, entry in ipairs(upgrades) do
        local entity = entry.entity
        local here = in_room and in_room[i]
        if here == nil then
            here = entity and entity.valid and entity.force_index == owner and entity.surface_index == index
                and remote_api.find_surrounding_factory_by_surface_index(index, entity.position) == factory
        end
        if here then
            local target, quality = entity.get_upgrade_target()
            if target and quality then
                local name, grade = target.name, quality.name
                local item = placement_item(entity_items, target, name)
                local same = name == entry.name and grade == entry.quality
                -- Recheck the oldest marks against the live target already read here.
                -- A changed target still contributes its current item to retain below.
                local taken = entry.dispatched
                if same and i <= recheck then taken = not entity.is_registered_for_upgrade() end
                local waiting = same and not taken
                local unit = same and (taken or assigned) and entity.unit_number
                local order = waiting and assigned and assigned[unit]
                if order and carries_placement(order, item, grade) then waiting = false end
                if same and not waiting then dispatched = remember_target(dispatched, unit, entity) end
                add_item(retain, waiting and requests, item, grade)
            end
        end
    end
    local stock, returning = eject_unneeded_items(factory, retain)
    create_or_remove_item_request_proxies(factory, requests, stock, returning, dispatched, partial, retain)
end

-- is_registered_for_upgrade is O(the force's upgrade queue), not an O(1) flag.
-- Keep its dispatched-robot semantics, but do at most 32 checks per tick across ALL factories.
-- A complete snapshot is published at once: rotating partial requests would cancel slow deliveries.
local UPGRADE_CHECKS_PER_TICK = 32
local JOBS_PER_TICK = 8

local function marked_entities(factory)
    return factory.inside_surface.find_entities_filtered {
        area = factorissimo.factory_interior_area(factory), to_be_upgraded = true, force = factory.force
    }
end

local function enqueue(queue, job)
    queue.tail = queue.tail + 1
    queue.entries[queue.tail] = job
end
factorissimo.register_delayed_function("factory_construction_requests", function()
    local queue = storage.factory_construction_queue
    if not queue then return end
    if queue.work_tick == game.tick then return end
    queue.work_tick = game.tick
    local remaining = UPGRADE_CHECKS_PER_TICK
    for _ = 1, JOBS_PER_TICK do
        if remaining == 0 or queue.head > queue.tail then break end
        local job = queue.entries[queue.head]
        queue.entries[queue.head] = nil
        queue.head = queue.head + 1
        local factory = storage.factories[job.id]
        local upgrade = factory and factory.roboport_upgrade
        -- Release just the stranded pointer when its exact queue entry is consumed.
        -- No on_load writes, no disposal of unverified helpers, cargo or proxies.
        local unbound = unbound_jobs and unbound_jobs[job]
        if unbound then
            unbound_jobs[job] = nil
            for owner in pairs(unbound) do
                if owner ~= upgrade and owner.request_job == job then owner.request_job = nil end
            end
        end
        if upgrade and upgrade.request_job == job then
            if job.id ~= factory.id or (job.force_index and factory.force and factory.force.valid and job.force_index ~= factory.force.index) then
                cancel_requests(upgrade)
            elseif can_request(factory) and upgrade.request_job == job then
                if not job.all_marks then
                    -- An old job has already discarded negative samples. Replace its input once,
                    -- in the same FIFO slot, without publishing an incomplete proxy set.
                    job.entities, job.cursor, job.waiting, job.retain = marked_entities(factory), 1, {}, nil
                    job.force_index, job.all_marks = factory.force.index, true
                end
                local earlier = #job.waiting
                local owner, index = factory.force.index, factory.inside_surface.index
                local final_slice = job.cursor + remaining > #job.entities
                while remaining > 0 and job.cursor <= #job.entities do
                    local entity = job.entities[job.cursor]
                    job.entities[job.cursor] = false -- keep the array dense, release stale references
                    job.cursor = job.cursor + 1
                    remaining = remaining - 1
                    if entity and entity.valid and entity.force_index == owner and entity.surface_index == index then
                        local target, quality = entity.get_upgrade_target()
                        if target and quality then
                            -- Only the publication tick's registration is authoritative. Earlier
                            -- negatives can become waiting again without losing their mark.
                            job.waiting[#job.waiting + 1] = {entity = entity, name = target.name, quality = quality.name,
                                dispatched = final_slice and not entity.is_registered_for_upgrade() or nil}
                        end
                    end
                end
                if job.cursor > #job.entities then
                    -- An assignment can change between slices without changing the mark.
                    -- Refresh all earlier marks when possible. For a larger
                    -- set spend only spare probes on the oldest marks first;
                    -- do not take a partial recheck's budget from a queued job.
                    local recheck = 0
                    if earlier <= remaining then
                        recheck = earlier
                    elseif #job.waiting <= UPGRADE_CHECKS_PER_TICK then
                        queue.head = queue.head - 1
                        queue.entries[queue.head] = job -- first next tick, with the full shared budget
                        break
                    elseif queue.head > queue.tail then
                        recheck = remaining
                    end
                    local assigned, in_room
                    if earlier > recheck then
                        assigned, in_room = assigned_upgrades(factory, job.waiting, recheck + 1, earlier)
                    end
                    -- Debit even stale marks, preserving the shared budget and FIFO order.
                    remaining = remaining - recheck
                    upgrade.request_job = nil
                    publish_requests(factory, job.waiting, recheck, assigned, in_room)
                else
                    enqueue(queue, job)
                end
            else
                cancel_requests(upgrade)
            end
        end
    end
    if queue.head <= queue.tail then
        factorissimo.execute_later("factory_construction_requests", 1)
    else
        storage.factory_construction_queue = nil
        unbound_jobs = nil
    end
end)

local function update_construction_requests(factory)
    local upgrade = factory.roboport_upgrade
    if not can_request(factory) then
        if upgrade then cancel_requests(upgrade) end
        return
    end
    if upgrade.request_job then return end
    local entities = marked_entities(factory)
    if #entities == 0 then publish_requests(factory, {}, 0); return end
    local job = {id = factory.id, force_index = factory.force.index, entities = entities, cursor = 1, waiting = {}, all_marks = true}
    upgrade.request_job = job
    local queue = storage.factory_construction_queue
    if not queue then
        queue = {head = 1, tail = 0, entries = {}}
        storage.factory_construction_queue = queue
        factorissimo.execute_later("factory_construction_requests", 1)
    end
    enqueue(queue, job)
end

-- Keep the established discovery tick for every ID, including pending deliveries.
factorissimo.on_nth_tick(64, function(event)
    local group = request_groups[(event.tick / 64) % 4]
    if not group then return end
    for _, factory in members(group) do update_construction_requests(factory) end
end)

local function subtract_item(requests, name, quality, available)
    local grades = requests[name]
    local count = grades and grades[quality]
    if not count then return end
    local missing = count - available
    grades[quality] = missing > 0 and missing or nil
    if missing <= 0 and not next(grades) then requests[name] = nil end
end

local function subtract_stock(requests, contents, reserved)
    for _, item in pairs(contents) do
        local count = item.count
        local grades = reserved and reserved[item.name]
        local held = grades and grades[item.quality]
        if held then
            local used = math.min(count, held)
            count, grades[item.quality] = count - used, held - used
        end
        subtract_item(requests, item.name, item.quality, count)
    end
end

-- target_item contains prototypes; item_to_place contains names.
local function order_material(order)
    local item = order.target_item
    if item then return item.name.name, item.quality and item.quality.name or "normal", order.target_count end
    item = order.item_to_place
    if item then return item.name, item.quality, item.count end
end

-- A different provider's stock is not in the factory ledger. Bound all of its
-- direct pickup promises together by what is still physically there, per grade.
local function provider_stock(providers, source, name, grade)
    local unit = source.unit_number
    if not unit then return end
    local items = providers[unit]
    if not items then items = {}; providers[unit] = items end
    local grades = items[name]
    if not grades then grades = {}; items[name] = grades end
    if not grades[grade] then
        local inv = source.get_inventory(defines.inventory.chest)
        grades[grade] = inv and inv.get_item_count {name = name, quality = grade} or 0
    end
    return grades
end

-- A delivery to another target cannot pay for the chest's own repair reserve.
local function credit_limit(requests, name, grade)
    local wanted = requests[name] and requests[name][grade]
    if not wanted then return 0 end
    if name == REPAIR_PACK and grade == "normal" then return wanted - REPAIR_PACK_STOCK end
    return wanted
end

local function needs_delivery_credit(requests, partial)
    if not next(requests) then return false end
    for _, row in pairs(partial) do
        for _, item in ipairs(row.items) do
            if item.count > 0 and credit_limit(requests, item.name, item.quality) > 0 then return true end
        end
    end
    return false
end

local function delivery_supply(robot, pickup, providers, name, grade)
    if not pickup then
        local cargo = robot.get_inventory(defines.inventory.robot_cargo)
        return cargo and cargo.get_item_count {name = name, quality = grade} or 0
    end
    local material, quality, count = order_material(pickup)
    if material ~= name or quality ~= grade or not count or count <= 0 then return 0 end
    local grades = provider_stock(providers, pickup.target, name, grade)
    return grades and math.min(count, grades[grade]) or 0, grades
end

local function credit_delivery(requests, remaining, robot, order, pickup, providers)
    local name, grade, amount = order_material(order)
    local wanted = credit_limit(requests, name, grade)
    if wanted <= 0 or not amount or amount <= 0 then return end
    local grades, budget
    for _, item in ipairs(remaining) do
        if item.name == name and item.quality == grade and item.count > 0 then
            if not budget then
                budget, grades = delivery_supply(robot, pickup, providers, name, grade)
                budget = math.min(wanted, amount, budget)
                if budget <= 0 then return end
            end
            local paid = math.min(budget, item.count)
            -- This is a private item_requests snapshot, not the live plan.
            item.count, budget = item.count - paid, budget - paid
            if grades then grades[grade] = grades[grade] - paid end
            subtract_item(requests, name, grade, paid)
            if budget == 0 then return end
        end
    end
end

-- A stock covering every target of its grade already covers both waiting and
-- dispatched jobs. The repair floor is additional policy, not itself a target.
local function contested_stock(contents, requests, retain)
    for _, row in ipairs(contents) do
        local name, grade = row.name, row.quality
        local wanted = requests[name] and requests[name][grade]
        if wanted then
            local total = retain[name] and retain[name][grade]
            if total and ((total > wanted and total > row.count) or (name == REPAIR_PACK and grade == "normal")) then
                return true
            end
        end
    end
    return false
end

local function committed_stock(chest, requests, dispatched, partial)
    local home = chest.logistic_network
    local types, reserved, providers = defines.robot_order_type
    local function scan(network)
        for _, robot in ipairs(network.construction_robots) do
            local orders = robot.robot_order_queue
            local pickup = #orders == 2 and orders[1].type == types.pickup and orders[1]
            local job = pickup and orders[2] or #orders == 1 and orders[1]
            if not job then goto continue end
            local source = pickup and pickup.target
            -- The pickup total alone includes unrelated consumers. Only reserve our
            -- stock for a direct pair whose target was excluded from THIS request.
            if source == chest then
                if network ~= home or not dispatched or (job.type ~= types.construct and job.type ~= types.upgrade
                    and job.type ~= types.deliver_items) then goto continue end
                local target = job.target
                if target and target.valid and dispatched[target.unit_number] == target then
                    local name, grade, n = order_material(pickup)
                    local use, quality, count = order_material(job)
                    if n and count and name == use and grade == quality and requests[name] and requests[name][grade] then
                        reserved = reserved or {}
                        tally(reserved, name, grade, math.min(n, count))
                    end
                end
            elseif partial and job.type == types.deliver_items then
                -- Storage pickups are already counted by subtract_stock. Other
                -- providers need an exact pair; after pickup require actual cargo.
                local target = job.target
                local pending = target and target.valid and partial[target.unit_number]
                if not pending or pending.target ~= target then goto continue end
                if pickup then
                    if not (source and source.valid and source.type == "logistic-container" and source.force == chest.force
                        and source.surface == chest.surface and source.logistic_network == network) then goto continue end
                    providers = providers or {}
                end
                credit_delivery(requests, pending.items, robot, job, pickup, providers)
            end
            ::continue::
        end
    end
    if home and home.valid then scan(home) end
    if partial then
        -- An MK4 can fit a second, disconnected network covering the same request.
        -- Query the actual targets; visit each additional network once, not once per line.
        local find_networks, force = chest.surface.find_logistic_networks_by_construction_area, chest.force
        local seen, previous
        for _, row in pairs(partial) do
            local target = row.target
            if target.valid then
                for _, network in ipairs(find_networks(target.position, force)) do
                    if network ~= home and network ~= previous and network.valid then
                        previous = network
                        local id = network.network_id
                        seen = seen or {}
                        if not seen[id] then seen[id] = true; scan(network) end
                    end
                end
            end
        end
    end
    return reserved
end

-- A cancelled delivery can leave every slot occupied. Only after the empty-slot
-- cursor is exhausted, index the unreserved, plain stacks once for this publication.
local function partial_request_slots(inventory, size, reserved, requests, incoming, proxies)
    -- Reuse the contents already read for stock accounting. A missing grade or
    -- an existing order needs no second slot walk. false = still looking.
    local slots, pending = {}, 0
    for _, item in pairs(incoming) do
        local name, grade = item.name, item.quality
        local wanted, issued = requests[name], proxies[name]
        if wanted and wanted[grade] and not (issued and issued[grade]) then
            local prototype = prototypes.item[name]
            if prototype.type == "item" and prototype.stackable then
                local found = slots[name]
                if not found then found = {}; slots[name] = found end
                if found[grade] == nil then found[grade], pending = false, pending + 1 end
            end
        end
    end
    if pending == 0 then return slots end
    for i = 1, size do
        if not reserved[i] then
            local stack = inventory[i]
            local found = stack.valid_for_read and slots[stack.name]
            if found then
                local grade = stack.quality.name
                if found[grade] == false and stack.health == 1 and stack.spoil_tick == 0
                    and stack.count < stack.prototype.stack_size * STACK_SIZE_MULTIPLIER then
                    found[grade], pending = i, pending - 1
                    if pending == 0 then break end
                end
            end
        end
    end
    return slots
end

create_or_remove_item_request_proxies = function(factory, requests_by_itemname, stock, returning, dispatched, deliveries, retain)
    local roboport_upgrade = factory.roboport_upgrade
    if not roboport_upgrade then return end
    roboport_upgrade.item_request_proxies = roboport_upgrade.item_request_proxies or {}
    local item_request_proxies = roboport_upgrade.item_request_proxies

    local requester = roboport_upgrade.requester
    if not (requester and requester.valid) then return end
    local requester_inventory = requester.get_inventory(defines.inventory.chest)
    local storage = roboport_upgrade.storage
    if not (storage and storage.valid) then return end

    local incoming = requester_inventory.get_contents()
    stock = stock or storage.get_inventory(defines.inventory.chest).get_contents()
    -- When no excluded job can reserve stock, ordinary supply and cargo are
    -- additive. Keep the original order for demand above the repair-pack floor:
    -- that floor limits cargo credit, not what the chest itself can supply.
    local after_stock = deliveries and not dispatched and credit_limit(requests_by_itemname, REPAIR_PACK, "normal") <= 0
    local reserved
    if deliveries and not after_stock then
        reserved = committed_stock(storage, requests_by_itemname, dispatched, deliveries)
    end
    subtract_stock(requests_by_itemname, incoming)
    if returning then subtract_item(requests_by_itemname, returning.name, returning.quality.name, returning.count) end
    if not deliveries and dispatched and contested_stock(stock, requests_by_itemname, retain) then
        reserved = committed_stock(storage, requests_by_itemname, dispatched)
    end
    subtract_stock(requests_by_itemname, stock, reserved)
    if after_stock and needs_delivery_credit(requests_by_itemname, deliveries) then
        -- Keep even the covered positions: one may reveal another serving network.
        committed_stock(storage, requests_by_itemname, nil, deliveries)
    end
    -- Typically the repair reserve is already stocked. Old proxies still require cleanup.
    if not next(requests_by_itemname) and not next(item_request_proxies) then return end

    -- forget delivered proxies, destroy the ones that are no longer needed, remember the slots of the rest
    local already_occupied_inventory_indexes = {}
    local proxy_slots = {} -- "item/quality" -> requester slot already used by the existing proxy
    local proxy_counts = {}
    for item_name, by_quality in pairs(item_request_proxies) do
        if type(by_quality) ~= "table" then
            if by_quality.valid then by_quality.destroy() end -- a proxy stored by a very old version
            item_request_proxies[item_name] = nil
        else
            for quality, proxy in pairs(by_quality) do
                if not proxy.valid then
                    by_quality[quality] = nil
                elseif not (requests_by_itemname[item_name] and requests_by_itemname[item_name][quality]) then
                    proxy.destroy()
                    by_quality[quality] = nil
                else
                    for _, insert_plan in pairs(proxy.insert_plan) do
                        for _, inventory_locator in pairs(insert_plan.items.in_inventory or {}) do
                            -- inventory_locator.stack is 0-indexed. adjust.
                            local slot = inventory_locator.stack + 1
                            already_occupied_inventory_indexes[slot] = true
                            proxy_slots[item_name .. "/" .. quality] = slot
                            proxy_counts[item_name .. "/" .. quality] = inventory_locator.count or 1
                        end
                    end
                end
            end
            if not next(by_quality) then item_request_proxies[item_name] = nil end
        end
    end

    local cursor, size = 1, #requester_inventory
    local partial
    for item_name, requests_by_quality in pairs(requests_by_itemname) do
        local grades = item_request_proxies[item_name]
        for quality, count in pairs(requests_by_quality) do
            local proxy = grades and grades[quality]
            local key = proxy and proxy.valid and (item_name .. "/" .. quality)
            local next_available_inventory_slot = key and proxy_slots[key]
            while not next_available_inventory_slot and cursor <= size do
                if not already_occupied_inventory_indexes[cursor] and not requester_inventory[cursor].valid_for_read then
                    next_available_inventory_slot = cursor
                end
                cursor = cursor + 1
            end
            if not next_available_inventory_slot and not key and next(incoming) then
                partial = partial or partial_request_slots(requester_inventory, size, already_occupied_inventory_indexes,
                    requests_by_itemname, incoming, item_request_proxies)
                next_available_inventory_slot = partial[item_name] and partial[item_name][quality]
            end
            if not next_available_inventory_slot then goto next_request end

            local capacity = prototypes.item[item_name].stack_size * STACK_SIZE_MULTIPLIER
            if (key or partial) and next(incoming) then
                -- Also bound a live order if demand grows between two deliveries.
                local stack = requester_inventory[next_available_inventory_slot]
                if stack.valid_for_read then capacity = capacity - stack.count end
            end
            count = math.min(count, capacity)
            if count <= 0 or (key and proxy_counts[key] == count) then goto next_request end
            local insert_plan = {{
                id = {
                    name = item_name,
                    quality = quality,
                },
                items = {
                    in_inventory = {{inventory = defines.inventory.chest, stack = next_available_inventory_slot - 1, count = count}}
                }
            }}

            if key then
                proxy.insert_plan = insert_plan
            else
                local created = requester.surface.create_entity {
                    name = "item-request-proxy",
                    position = requester.position,
                    target = requester,
                    modules = insert_plan,
                    force = requester.force_index
                }
                if created then
                    if not grades then grades = {}; item_request_proxies[item_name] = grades end
                    grades[quality] = created
                end
            end
            ::next_request::
        end
    end
end

-- smaller update function to transfer items from the requester chest to the construction chest
factorissimo.on_nth_tick(43, function()
    for _, factory in members(requesters) do
        local roboport_upgrade = factory.roboport_upgrade
        if not can_request(factory) then factorissimo.stop_factory_requests(factory); goto continue end
        local requester = roboport_upgrade.requester
        local storage = roboport_upgrade.storage
        local requester_inventory = requester.get_inventory(defines.inventory.chest)
        local empty = requester_inventory.is_empty()
        if empty and not roboport_upgrade.return_ejection then goto continue end
        local storage_inventory = storage.get_inventory(defines.inventory.chest)
        if not empty and not storage_inventory.is_full() then
            for i = 1, #requester_inventory do
                local stack = requester_inventory[i]
                if stack.valid_for_read then
                    local count = stack.count
                    -- Keep slot priority and the 50x requester stacks; the engine moves only what fits.
                    local inserted = storage_inventory.transfer_from_stack(stack)
                    if inserted < count and storage_inventory.is_full() then break end
                end
            end
        end
        -- A blocked return is already counted as supply. Retry after ordinary imports,
        -- even with an empty requester, without waiting for another complete mark scan.
        if roboport_upgrade.return_ejection and not roboport_upgrade.ejection_proxy then
            local slot = roboport_upgrade.ejector.get_inventory(defines.inventory.chest)[1]
            return_to_storage(roboport_upgrade, storage_inventory, slot)
        end

        ::continue::
    end
end)

factorissimo.on_event(defines.events.on_gui_opened, function(event)
    local gui_type = event.gui_type
    if gui_type ~= defines.gui_type.entity then return end
    local entity = event.entity
    if not entity or not entity.valid then return end
    if entity.type ~= "roboport" then return end

    local robot_inventory = entity.get_inventory(defines.inventory.roboport_robot)
    robot_inventory.remove {name = FACTORY_HIDDEN_CONSTRUCTION_ROBOT, count = 10000} -- bad! no contraband
end)
