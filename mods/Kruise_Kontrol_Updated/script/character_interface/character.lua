local States = require("script/character_interface/states/states")
local util = require("script/character_script_util")

local script_data =
{
    characters = {}
}

-- Only the character library consumes on_tick. Rebuild this local set on load;
-- keep the original character order, not the order in which jobs were started.
local active, ticking, on_tick = {}, false, nil
local function sync_tick()
    local needed = next(active) ~= nil
    if needed == ticking then return end
    script.on_event(defines.events.on_tick, needed and on_tick or nil)
    ticking = needed
end

local function stack_changed(character)
    local id = character.index
    if script_data.characters[id] ~= character then return end
    active[id] = character.state_stack[1] and true or nil
    sync_tick()
end

local Character = {}

Character.metatable =
{
    __index = Character,
}

function Character.get_character(unit_number)
    local character = script_data.characters[unit_number]
    if character and character.entity.valid then
        return character
    end
end

function Character.new(character_entity)
    if character_entity.type ~= "character" then
        error("Интерфейс персонажа работает только с сущностями типа character." .. character_entity.type)
    end

    script.register_on_object_destroyed(character_entity)

    local character =
    {
        entity = character_entity,
        state_stack = {},
        index = character_entity.unit_number,
    }

    setmetatable(character, Character.metatable)

    script_data.characters[character.index] = character
    stack_changed(character) -- May replace a previous wrapper of the same unit.
    return character
end

function Character:update()
    local state = self.state_stack[1]
    if state and self.entity.valid and state.update then
        state:update()
    end
end

function Character:pop_state(dont_update_state)
    self:print("Снято состояние " .. self.state_stack[1].type)
    table.remove(self.state_stack, 1)
    if not self.state_stack[1] then stack_changed(self) end
    --maybe?
    if dont_update_state == nil or dont_update_state == false then
        self:update()
    end
end

function Character:push_state(state)
    self:print("Добавлено в стек состояние " .. state.type)
    table.insert(self.state_stack, 1, state)
    if not self.state_stack[2] then stack_changed(self) end
end

function Character:emplace_state(state)
    self:print("Вставлено состояние " .. state.type)
    table.insert(self.state_stack, state)
    if not self.state_stack[2] then stack_changed(self) end
end

function Character:clear_state()
    for k, state in pairs(self.state_stack) do
        if state.cleanup then
            state:cleanup()
        end
    end
    self.state_stack = {}
    stack_changed(self)
end

function Character:follow(target, distance)
    self:push_state(States.follow(self, target, distance))
end

local resource_type =
{
    ["resource"] = true,
    ["tree"] = true,
    ["simple-entity"] = true
}

function Character:get_mining_distance(type)
    if type and resource_type[type] then
        return self.entity.resource_reach_distance
    else
        return self.entity.reach_distance
    end
end

function Character:get_repair_distance()
    return self.entity.reach_distance
end

function Character:get_reach_distance()
    return self.entity.reach_distance
end

function Character:get_slurp_distance()
    return self.entity.item_pickup_distance
end

function Character:get_build_distance()
    return self.entity.build_distance
end

function Character:can_reach_entity(entity)
    return self.entity.can_reach_entity(entity)
end

function Character:distance(entity_or_position)
    return util.distance(self.entity.position, entity_or_position.position or entity_or_position)
end

function Character:move_to(entity_or_position, distance, timeout)
    local vehicle = self:get_vehicle()
    if vehicle then
        if vehicle.type == "spider-vehicle" then
            self:push_state(States.moving_spider(self, entity_or_position, distance, timeout))
            return
        end
        if vehicle.type == "car" then
            self:push_state(States.moving_vehicle(self, entity_or_position, distance or 10, timeout))
            return
        end
    end
    self:push_state(States.moving(self, entity_or_position, distance, timeout))
end

function Character:approach(destination, distance, timeout)
    local job = self.state_stack[1]
    -- A job gets one approach until it can actually act on the target. Even an
    -- exhausted path may end just outside the engine's interaction range.
    if job.approach_result then return false end
    job.approach_result = "pending"
    self:move_to(destination, math.max(0, distance), timeout or 3600)
    return true
end

function Character:finish_movement(reached)
    local job = self.state_stack[2]
    if job and job.approach_result == "pending" then
        job.approach_result = reached and "arrived" or "failed"
    end
    self:pop_state()
end

function Character:mine(entity, amount)
    self:push_state(States.mining(self, entity, amount))
end

function Character:batch_job(job_type, entities, force_index)
    self:push_state(States.batch_job(self, job_type, entities, force_index))
end

function Character:find_and_batch(job_type, param, first_target)
    local state = States.find_and_batch(self, job_type, param)
    if first_target then
        state:skip_target(first_target)
    end
    self:push_state(state)
end

function Character:repair(entity)
    self:push_state(States.repair(self, entity))
end

function Character:upgrade(entity, force_index)
    self:push_state(States.upgrade(self, entity, force_index))
end

function Character:attack(entity, timeout)
    self:push_state(States.attack(self, entity, timeout))
end

function Character:attack_area(position, radius)
    self:push_state(States.combat(self, position, radius))
end

function Character:build_ghost(entity)
    self:push_state(States.build_ghost(self, entity))
end

function Character:wait(ticks)
    self:push_state(States.idle(self, ticks))
end

function Character:nearest_enemy(radius, position)
    return self.entity.surface.find_nearest_enemy
        {
            position = position or self.entity.position,
            max_distance = radius or 64,
            force = self.entity.force
        }
end

function Character:defer_job(position, entity)
    self:emplace_state(States.deferred_job(self, position, entity))
end

function Character:is_idle()
    return not self.state_stack[1]
end

function Character:clear_remark()
    if not self.remark_id then return end
    return self.remark_id.destroy()
end

function Character:remark(string, color)
    self:clear_remark()
    self.remark_id = rendering.draw_text
        {
            text = string,
            surface = self.entity.surface,
            target = self.entity,
            target_offset = { 0, -3 },
            color = color or { 1, 1, 1 },
            scale = 1,
            time_to_live = 120,
            forces = { self.entity.force },
            players = { self.player },
            visible = true,
            draw_on_ground = false,
            orientation = 0,
            alignment = "center",
            scale_with_zoom = true,
            only_in_alt_mode = false
        }
end

local can_follow =
{
    ["car"] = true,
    ["locomotive"] = true,
    ["cargo-wagon"] = true,
    ["fluid-wagon"] = true,
    ["artillery-wagon"] = true,
    ["unit"] = true,
    ["character"] = true,

}

function Character:determine_job(entity, position)
    if not (entity and entity.valid) then
        self:remark { "move-command", string.format("(%.0f, %.0f)", position.x, position.y) }
        self:move_to { position.x, position.y }
        return
    end

    if self.entity.vehicle then
        -- If we're in a vehicle, we just go to the position
        self:remark { "move-command", string.format("(%.0f, %.0f)", position.x, position.y) }
        self:move_to { position.x, position.y }
        return
    end

    local force = entity.force

    if force == self.entity.force then
        if entity.type == "entity-ghost" then
            self:remark { "build-command" }
            self:find_and_batch("build", { type = "entity-ghost", force = force })
            self:build_ghost(entity, -1)
            return
        end

        if entity.type == "tile-ghost" then
            self:remark { "build-command" }
            self:find_and_batch("build", { type = "tile-ghost", force = force })
            self:build_ghost(entity, -1)
            return
        end

        if entity.to_be_deconstructed() then
            self:remark { "deconstruct-command" }
            self:find_and_batch("mine", { to_be_deconstructed = true, force = force })
            self:mine(entity, -1)
            return
        end

        if entity.get_health_ratio() and entity.get_health_ratio() < 1 then
            self:remark { "repair-command" }
            self:find_and_batch("repair", { radius = 50, force = force }, entity)
            self:repair(entity)
            return
        end

        if entity.to_be_upgraded() then
            self:remark { "upgrade-command" }
            self:find_and_batch("upgrade", { to_be_upgraded = true, force = force.index })
            self:upgrade(entity, force.index)
            return
        end

        local fuel_inventory = entity.get_fuel_inventory()
        if fuel_inventory and fuel_inventory.is_empty() then
            self:remark { "fuel-command" }
            self:find_and_batch("fuel", { radius = 50, force = force })
            self:fuel_entity(entity)
            return
        end
    end

    if entity.to_be_deconstructed() and (force.name == "neutral") then
        self:remark { "deconstruct-command" }
        self:find_and_batch("mine", { to_be_deconstructed = true, force = { "neutral", self.entity.force.name } })
        self:mine(entity, -1)
        return
    end

    if entity.type == "resource" then
        self:remark { "mine-entity-command", entity.localised_name }
        self:find_and_batch("mine", { type = "resource", name = entity.name, amount = -1 })
        self:mine(entity, -1)
        return
    end

    if entity.type == "tree" then
        self:remark { "mine-trees-command" }
        self:find_and_batch("mine", { type = "tree" })
        self:mine(entity, -1)
        return
    end

    if entity.type == "simple-entity" and force.name == "neutral" then
        self:remark { "mine-entity-command", entity.localised_name }
        self:find_and_batch("mine", { type = "simple-entity" })
        self:mine(entity, -1)
        return
    end

    if self.entity.force.get_cease_fire(entity.force) == false then
        self:remark { "attack-command" }
        --self:find_and_batch("attack", {radius = 50, force = entity.force})
        self:attack_area(entity.position, 64)
        return
    end

    if can_follow[entity.type] then
        self:remark { "follow-command", entity.localised_name }
        self:follow(entity)
    else
        self:remark { "move-command", entity.localised_name }
        self:move_to(entity)
    end
end

function Character:is_moving()
    return self.state_stack[1] and self.state_stack[1].type == States.moving.type
end

function Character:craft_item(name, count)
    self:print("Поручено найти предмет " .. name .. " x" .. count)
    self:push_state(States.craft_item(self, name, count))
end

function Character:get_mining_progress()
    return self.entity.character_mining_progress
end

function Character:find_item(name, count)
    self:push_state(States.find_item(self, name, count))
end

function Character:has_item(name, count)
    return self.entity.get_item_count(name) >= ((count or 1))
end

function Character:get_item_count(name)
    return self.entity.get_item_count(name)
end

function Character:find_entities_filtered(param)
    return self.entity.surface.find_entities_filtered(param)
end

function Character:find_entity(param)
    param.limit = 1
    local entities = self.entity.surface.find_entities_filtered(param)
    return entities[1]
end

function Character:is_entity_nearby(radius, param)
    --Slightly optimised, will return true if there is any of the entity matching the params nearby.
    local param = param or {}
    param.position = self:get_position()
    param.radius = radius or 64
    param.limit = 1
    return self.entity.surface.count_entities_filtered(param) > 0
end

function Character:get_forces(type)
    if type == "any" then return nil end
    if type == "enemy" then return self:get_enemy_forces() end
    if type == "friend" then return self:get_friend_forces() end
    if type == "neutral" then return self:get_neutral_forces() end
end

function Character:get_enemy_forces()
    local forces = {}
    local our_force = self.entity.force
    for k, force in pairs(game.forces) do
        if our_force.get_cease_fire(force) == false then
            forces[k] = force.name
        end
    end
    return forces
end

function Character:get_friend_forces()
    local forces = {}
    local our_force = self.entity.force
    for k, force in pairs(game.forces) do
        if our_force.get_friend(force) then
            forces[k] = force.name
        end
    end
    return forces
end

function Character:get_neutral_forces()
    local forces =
    {
        [game.forces.neutral.index] = "neutral"
    }
    local our_force = self.entity.force
    for k, force in pairs(game.forces) do
        if our_force.get_cease_fire(force) and not our_force.get_friend(force) then
            forces[k] = force.name
        end
    end
    return forces
end

function Character:placement_item(job, alternatives, quality)
    local inventory = self.entity.get_main_inventory()
    if not inventory then return end
    for _, item in pairs(alternatives or {}) do
        if inventory.get_item_count { name = item.name, quality = quality } >= item.count then
            return { name = item.name, quality = quality, count = item.count }
        end
    end
    -- The automatic fetch/craft jobs work with normal quality only.
    if quality ~= "normal" then return end
    job.searched_placement_items = job.searched_placement_items or {}
    for _, item in pairs(alternatives or {}) do
        if not job.searched_placement_items[item.name] then
            job.searched_placement_items[item.name] = true
            self:find_item(item.name, item.count)
            return nil, true
        end
    end
end

function Character:with_item_payment(item, action)
    local inventory = self.entity.get_main_inventory()
    local filter = { name = item.name, quality = item.quality }
    if not inventory or inventory.get_item_count(filter) < item.count then return end

    -- Reserve real stacks before raising build events. A failed build must
    -- return their health, tags and equipment as well as the name and quality.
    local surface, position, force = self.entity.surface, self.entity.position, self.entity.force
    local payment = game.create_inventory(math.min(item.count, #inventory))
    local remaining = item.count
    for i = 1, #payment do
        local stack = inventory.find_item_stack(filter)
        if not stack or not payment[i].transfer_stack(stack, math.min(stack.count, remaining)) then break end
        remaining = remaining - payment[i].count
        if remaining == 0 then break end
    end
    local result
    if remaining == 0 then result = action() end
    if not result then
        for i = 1, #payment do
            local stack = payment[i]
            if stack.valid_for_read then
                if inventory.valid then stack.count = stack.count - inventory.insert(stack) end
                if stack.valid_for_read and surface.valid then
                    surface.spill_item_stack { position = position, stack = stack, force = force, allow_belts = false }
                end
            end
        end
    end
    payment.destroy()
    return result
end

function Character:can_craft_recipe(recipe)
    if not recipe.enabled then return end

    -- Factorio 2.1: recipe category became categories (several per recipe); any of them the character has will do
    local crafting_categories = self.entity.prototype.crafting_categories
    local craftable = false
    for _, category in pairs(recipe.categories) do
        if crafting_categories[category] then
            craftable = true
            break
        end
    end
    if not craftable then return end

    for k, ingredient in pairs(recipe.ingredients) do
        if ingredient.type == "fluid" then return end
    end

    return true
end

function Character:find_nearby_entities(radius, param)
    if not radius then error("Укажите радиус.") end
    local param = param or {}
    param.position = self:get_position()
    param.radius = radius
    return self.entity.surface.find_entities_filtered(param)
end

function Character:update_every_n_ticks(n)
    return (game.tick + self.index) % n == 0
end

local locale_cache = {}
local get_localised_item_name = function(name)
    local localised_name = locale_cache[name]
    if localised_name then
        return localised_name
    end
    localised_name = prototypes.item[name].localised_name
    locale_cache[name] = localised_name
    return localised_name
end

function Character:take_item_stack(stack, count, source)
    --game.print(stack.name..": "..stack.count.."; wanted: "..count)

    local inventory = self.entity.get_main_inventory()
    local original = stack.count
    local name = stack.name
    if count > original then count = original end
    stack.count = count
    local given = inventory.insert(stack)
    if given > original then
        error("WTF" .. serpent.block({ stack = stack.name, wanted_count = count, given = given, stack_count = stack.count, original = original }))
    end
    stack.count = original - given
    --self:say("Took "..given)
    if given > 0 and source and source.valid and self.entity.player then
        self.entity.player.create_local_flying_text({
            text = { "", "+", given, " ", get_localised_item_name(name), " (", inventory.get_item_count(name), ")" },
            position = { source.position.x, source.position.y - 1 }
        })
        self.entity.player.play_sound { path = "utility/inventory_move" }
    end

    return given
end

function Character:give_item(name, count, target)
    local inventory = self.entity.get_main_inventory()
    if not inventory or inventory.get_item_count(name) < count then return 0 end
    local given = target.insert { name = name, count = count }
    if given == 0 then return 0 end
    inventory.remove { name = name, count = given }

    rendering.draw_text({
        surface = target.surface,
        target = target,
        position = { target.position.x, target.position.y - 1 },
        color = { r = 255, g = 255, b = 255 },
        time_to_live = 80,
        text = { "", "+", given, " ", get_localised_item_name(name), " (", self.entity.get_main_inventory().get_item_count(name), ")" }
    })

    if self.entity.player then
        self.entity.player.play_sound { path = "utility/inventory_move" }
    end

    return given
end

function Character:take_item(target, name, count)
    self:push_state(States.take_item(self, target, name, count))
end

function Character:take_item_from_belt(target, name, count)
    self:push_state(States.take_item_from_belt(self, target, name, count))
end

function Character:put_item(target, name, count)
    self:push_state(States.put_item(self, target, name, count))
end

function Character:fuel_entity(target)
    self:push_state(States.fuel_entity(self, target))
end

function Character:fuel_entities(entities)
    self:push_state(States.fuel_entities(self, entities))
end

local debug = false
function Character:print(text)
    if not debug then return end
    game.print(game.tick .. text)
    self:say(text)
end

function Character:say(text)
    self.entity.surface.create_entity { name = "tutorial-flying-text", text = text, position = { self.entity.position.x, self.entity.position.y - 1 } }
end

function Character:show_speech_bubble(text)
    if self.speech_bubble and self.speech_bubble.valid then
        self.speech_bubble.start_fading_out()
        self.speech_bubble = nil
    end
    if not text then return end
    self.speech_bubble = self.entity.surface.create_entity { name = "compi-speech-bubble", text = text, position = { self.entity.position.x, self.entity.position.y - 1 }, target = self.entity }
end

function Character:on_script_path_request_finished(event)
    local state = self.state_stack[1]
    if state and self.entity.valid and state.on_script_path_request_finished then
        state:on_script_path_request_finished(event)
    end
end

function Character:get_position()
    return self.entity.position
end

function Character:get_speed()
    return self.entity.character_running_speed
end

function Character:get_closest(entities)
    return self.entity.surface.get_closest(self.entity.position, entities)
end

function Character:get_vehicle()
    local vehicle = self.entity.vehicle

    if vehicle == nil and self.entity.player ~= nil then
        vehicle = self.entity.player.physical_vehicle
    end

    return vehicle
end

local direction_size = 2 * defines.direction.south
function Character:get_direction_to(entity_or_position)
    local position = entity_or_position.position or entity_or_position
    -- Angle in rads
    local angle = util.angle(position, self:get_position())

    -- Convert to orientation
    local orientation = (angle / (2 * math.pi)) - 0.25
    if orientation < 0 then orientation = orientation + 1 end

    --round to nearest 'direction'
    local direction = math.floor((orientation * direction_size) + 0.5)
    if direction == direction_size then direction = 0 end

    return direction
end

function Character:look_at(entity_or_position)
    local direction = self:get_direction_to(entity_or_position)
    self.entity.direction = direction
end

function Character:on_destroyed()
    --??
end

function Character:load()
    for k, state in pairs(self.state_stack) do
        local state_type = States[state.type]
        assert(state_type, "Что это за состояние? " .. state.type)
        setmetatable(state, state_type.metatable)
    end
end

on_tick = function(event)
    for k, character in pairs(script_data.characters) do
        character:update()
    end
end

local on_script_path_request_finished = function(event)
    if not ticking then return end
    for k, character in pairs(script_data.characters) do
        character:on_script_path_request_finished(event)
    end
end

local function on_player_used_spidertron_remote(event)
    local player = game.get_player(event.player_index)
    local selection = player and player.spidertron_remote_selection
    local commanded
    if selection and #selection > 0 then
        commanded = {}
        for _, spider in ipairs(selection) do
            if spider.valid then commanded[spider.unit_number] = true end
        end
    end
    -- The event has no vehicle list of its own. If selection is unavailable,
    -- release our claim rather than risk cancelling someone's native route.
    for _, character in pairs(script_data.characters) do
        local state = character.state_stack[1]
        if state and state.type == "moving_spider" and state.spider and state.spider.valid
            and (not commanded or commanded[state.spider.unit_number]) then
            state.native_override = true
        end
    end
end

local on_object_destroyed = function(event)
    if event.type ~= defines.target_type.entity then return end
    local unit_number = event.useful_id
    if not unit_number or unit_number == 0 then return end
    local character = script_data.characters[unit_number]
    if character then
        character:on_destroyed()
        script_data.characters[unit_number] = nil
        active[unit_number] = nil
        sync_tick()
    end
end

local lib = {}

lib.events =
{
    [defines.events.on_script_path_request_finished] = on_script_path_request_finished,
    [defines.events.on_player_used_spidertron_remote] = on_player_used_spidertron_remote,
    [defines.events.on_object_destroyed] = on_object_destroyed,
}

lib.on_load = function()
    script_data = storage.character_interface or script_data
    active = {}
    for k, character in pairs(script_data.characters) do
        setmetatable(character, Character.metatable)
        character:load()
        if character.state_stack[1] then active[k] = true end
    end
    sync_tick()
end

lib.on_init = function()
    storage.character_interface = storage.character_interface or script_data

    game.forces.player.set_cease_fire("neutral", true)
    game.forces.player.set_cease_fire("enemy", false)
    game.forces.player.set_cease_fire("player", true)
    game.forces.player.set_friend("player", true)

    game.forces.enemy.set_cease_fire("neutral", true)
    game.forces.enemy.set_cease_fire("player", false)
    game.forces.enemy.set_cease_fire("enemy", true)

    game.forces.neutral.set_cease_fire("neutral", true)
    game.forces.neutral.set_cease_fire("player", true)
    game.forces.neutral.set_cease_fire("enemy", false)
end

lib.new = function(character_entity)
    return Character.new(character_entity)
end

return lib
