local util = require("script/character_script_util")
local Attack = {}

Attack.metatable = { __index = Attack }

function Attack.new(Character, target, timeout)
    local state =
    {
        type = "attack",
        character = Character,
        target = target or error("Нет цели?"),
        tick_to_timeout = (timeout and game.tick + timeout) or nil
    }
    return setmetatable(state, Attack.metatable)
end

function Attack:prepare_gun()
    local gun_inventory = self.character.entity.get_inventory(defines.inventory.character_guns)
    local ammo_inventory = self.character.entity.get_inventory(defines.inventory.character_ammo)
    if not gun_inventory or not ammo_inventory then return false end
    local function loaded(index)
        local gun, ammo = gun_inventory[index], ammo_inventory[index]
        return gun and gun.valid_for_read and ammo and ammo.valid_for_read
    end
    local index = self.character.entity.selected_gun_index
    if loaded(index) then return true end

    for k = 1, math.min(#gun_inventory, #ammo_inventory) do
        if loaded(k) then
            self.character.entity.selected_gun_index = k
            return true
        end
    end

    --todo, find a pair of gun and ammo in the inventory.

    return false
end

function Attack:cleanup()
    self.character.entity.walking_state = { walking = false }
    self.character.entity.shooting_state = { state = defines.shooting.not_shooting, position = { 0, 0 } }
end

function Attack:finish(blocked)
    local parent = self.character.state_stack[2]
    if blocked and parent and parent.type == "combat" then parent.blocked = true end
    self:cleanup()
    self.character:pop_state()
end

function Attack:get_range()
    return self:get_attack_parameters().range - (self.target.get_radius() + 1)
end

function Attack:get_attack_parameters()
    return prototypes.item[self.character.entity.get_inventory(defines.inventory.character_guns)[self.character.entity.selected_gun_index].name].attack_parameters
end

function Attack:can_shoot()
    if util.distance(self.character:get_position(), self.target.position) > self:get_range() then
        return false
    end
    return self.character.entity.can_shoot(self.target, self.target.position)
end

local function entries(value)
    if not value then return {} end
    return value.type and {value} or value
end

local function has_effect(parameters, healing)
    local ammo = parameters and parameters.ammo_type
    if not ammo then return false end
    for _, trigger in pairs(entries(ammo.action)) do
        for _, delivery in pairs(entries(trigger.action_delivery)) do
            if not healing and delivery.type == "projectile" then return true end
            for _, effect in pairs(entries(delivery.target_effects)) do
                if effect.type == "damage" and effect.damage then
                    local amount = effect.damage.amount
                    if (healing and amount < 0) or (not healing and amount > 0) then return true end
                end
            end
        end
    end
    return false
end

local find_grenade = function(inventory)
    for k = 1, #inventory do
        local stack = inventory[k]
        if stack and stack.valid_for_read then
            if stack.type == "capsule" then
                local action = stack.prototype.capsule_action
                if action and action.type == "throw" then
                    if has_effect(action.attack_parameters, false) then
                        return stack
                    end
                end
            end
        end
    end
end

local find_fish = function(inventory)
    for k = 1, #inventory do
        local stack = inventory[k]
        if stack and stack.valid_for_read then
            if stack.type == "capsule" then
                local action = stack.prototype.capsule_action
                if action and action.type == "use-on-self" then
                    if has_effect(action.attack_parameters, true) then
                        return stack
                    end
                end
            end
        end
    end
end

function Attack:find_and_use_capsule(position)
    local player = self.character.entity.player
    if not player or player.controller_type ~= defines.controllers.character or not player.is_cursor_empty() then return end
    local inventory = player.get_main_inventory()
    if not inventory then return end

    local stack
    if self.character.entity.get_health_ratio() < 0.75 then
        stack = find_fish(inventory) or find_grenade(inventory)
    else
        stack = find_grenade(inventory)
    end

    if not stack then
        return
    end

    local cursor = player.cursor_stack
    local name, quality, number = stack.name, stack.quality.name, stack.item_number
    if not (cursor and cursor.valid and stack.swap_stack(cursor)) then return end
    local function still_ours()
        return player.valid and player.controller_type == defines.controllers.character
            and self.character:owns_body() and cursor.valid and cursor.valid_for_read
            and cursor.name == name and cursor.quality.name == quality and (not number or cursor.item_number == number)
    end
    if still_ours() and self.character.state_stack[1] == self then player.use_from_cursor(position) end
    if still_ours() then player.clear_cursor() end
end

function Attack:update()
    if self.tick_to_timeout and game.tick > self.tick_to_timeout then
        self:finish()
        return
    end

    local body = self.character.entity
    if not (self.target and self.target.valid and self.target.surface == body.surface
        and self.target.force ~= body.force and not body.force.get_friend(self.target.force)
        and not body.force.get_cease_fire(self.target.force) and (self.target.get_health_ratio() or 0) > 0) then
        self:finish()
        return
    end

    if not self:prepare_gun() then
        self:finish(true)
        return
    end

    if not self:can_shoot() then
        --We are out of range, move to range
        self.character.entity.shooting_state = { state = defines.shooting.not_shooting, position = self.target.position }
        self.character.entity.clear_selected_entity()
        if not self.character:approach(self.target, self:get_range() - self.target.get_radius(),
            self.tick_to_timeout and self.tick_to_timeout - game.tick) then self:finish(true) end
        return
    end

    self.approach_result = nil
    local direction = self.character:get_direction_to(self.target)
    if self.character:distance(self.target) < (self:get_range() * 0.8) then
        direction = (direction + defines.direction.south) % (defines.direction.south * 2)
        self.character.entity.walking_state = { walking = true, direction = direction }
    else
        local way = (((self.target.unit_number or 1) % 2 == 0) and defines.direction.east) or defines.direction.west
        direction = (direction + way) % (defines.direction.south * 2)
        self.character.entity.walking_state = { walking = true, direction = direction }
    end
    self.character.entity.update_selected_entity(self.target.position)
    self.character.entity.shooting_state = { state = defines.shooting.shooting_selected, position = self.target.position }

    if self.character:update_every_n_ticks(31) then
        self:find_and_use_capsule(self.target.position)
    end
end

return setmetatable(Attack, { __call = function(this, ...) return Attack.new(...) end })
