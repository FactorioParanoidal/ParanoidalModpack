local util = require("script/character_script_util")
local Moving = {}

Moving.metatable = { __index = Moving }

function Moving.new(Character, destination, radius, timeout)
    local state =
    {
        type = "moving",
        character = Character,
        destination = destination or error("Для создания состояния перемещения не указано место назначения."),
        radius = radius or 0.5,
        fail_count = -1,
        tick_to_timeout = (timeout and game.tick + timeout) or nil
    }
    return setmetatable(state, Moving.metatable)
end

function Moving:cleanup()
    self.character.entity.walking_state = { walking = false }
    self:clear_path()
end

function Moving:get_destination()
    --Since destination can be either an entity or a position directly...
    return self.destination.position or self.destination
end

function Moving:clear_path()
    util.restore_waypoints(self)
    for _, node in pairs(self.path or {}) do
        if node.rendering and node.rendering.valid then node.rendering.destroy() end
        node.rendering = nil
    end
    if self.next_node_render and self.next_node_render.valid then self.next_node_render.destroy() end
    self.next_node_render = nil
end

function Moving:render_path()
    local path = self.path
    if not path then return end
    for k, node in pairs(path) do
        local next_node = path[k + 1]
        if next_node then
            node.rendering = rendering.draw_line
                {
                    color = { 0, 1, 0, 0.5 },
                    width = 3,
                    dash_length = 0.5,
                    gap_length = 0.5,
                    from = node.position,
                    to = next_node.position,
                    surface = self.character.entity.surface,
                    players = { self.character.player },
                    visible = true,
                    draw_on_ground = true,
                    only_in_alt_mode = false,
                    time_to_live = 36000
                }
        end
    end
    self:render_path_to_node()
end

function Moving:render_path_to_node()
    if self.next_node_render and self.next_node_render.valid then self.next_node_render.destroy() end
    self.next_node_render = nil
    local node = self.path[self.path_tail or 1]
    if not node then return end
    self.next_node_render = rendering.draw_line
        {
            color = { 0, 1, 0, 0.5 },
            width = 3,
            dash_length = 0.5,
            gap_length = 0.5,
            to = self.character.entity,
            from = node.position,
            surface = self.character.entity.surface,
            players = { self.character.player },
            visible = true,
            draw_on_ground = true,
            only_in_alt_mode = false,
            time_to_live = 36000
        }
end

function Moving:get_destination_radius()
    return (self.destination and self.destination.get_radius and self.destination.get_radius() + self.radius) or self.radius
end

local flags = { cache = false, allow_destroy_friendly_entities = false, prefer_straight_paths = true, no_break = true }
function Moving:request_path()
    if self.path_request_index or (self.retry_tick and game.tick < self.retry_tick) then return end
    local entity = self.character.entity
    local destination = self:get_destination()
    local radius = self:get_destination_radius()
    --error(serpent.block(destination))
    local collision_mask = entity.prototype.collision_mask

    local armor = entity.get_inventory(defines.inventory.character_armor)
    local playerArmor = armor and armor[1]
    if playerArmor ~= nil and playerArmor.valid_for_read and playerArmor.name == "mech-armor" then
        collision_mask = { layers = {} }
    elseif entity.name == "character-jetpack" then
        --Jetpack mod compatibility
        collision_mask = { layers = {} }
    end

    self.character:request_path(self, entity.surface, {
        bounding_box = entity.prototype.collision_box,
        collision_mask = collision_mask,
        start = entity.position,
        goal = destination,
        force = entity.force,
        radius = radius,
        can_open_gates = true,
        path_resolution_modifier = self.fail_count,
        pathfind_flags = flags,
        entity_to_ignore = entity
    })

    self.requested_destination = destination
    self.character:print("Запрошен путь. ")
end

function Moving:finish(reached)
    self:cleanup()
    self.character:finish_movement(reached)
end

function Moving:move_to_next_node()
    local node = self.path[self.path_tail or 1]
    --self.character:print("Reached a waypoint.")
    --self.character.entity.teleport(node.position)
    util.drop_waypoints(self, 1)
    if node.rendering and node.rendering.valid then node.rendering.destroy() end
    node.rendering = nil
    self:render_path_to_node()
end

function Moving:follow_path()
    local node = self.path[self.path_tail or 1]
    if not node then
        self:finish(true)
        return
    end

    if util.distance(node.position, self.character:get_position()) < (self.character:get_speed()) then
        self:move_to_next_node()
    elseif self.character.entity.name == "character-jetpack" and util.distance(node.position, self.character:get_position()) < 15 then
        --Jetpack mod compatibility
        self:move_to_next_node()
    end

    node = self.path[self.path_tail or 1]
    if not node then
        self:finish(true)
        return
    end

    if node.needs_destroy_to_reach then
        if self:clear_obstacles(node.position) then
            return
        end
    end

    self.character.entity.walking_state = { walking = true, direction = self.character:get_direction_to(node.position) }
end

local rect_dist = function(position_1, position_2)
    local x1 = position_1.x or position_1[1]
    local x2 = position_2.x or position_2[1]

    local y1 = position_1.y or position_1[2]
    local y2 = position_2.y or position_2[2]

    return math.abs(x1 - x2) + math.abs(y1 - y2)
end

function Moving:check_path()
    --This is for the case where we are moving to an entity that might have moved!
    if not self.destination.position then return end
    if not self.requested_destination then return end

    local destination = self:get_destination()
    if rect_dist(destination, self.requested_destination) < 1 then return end

    if util.distance(self.character:get_position(), destination) < self.radius then
        return true
    end

    -- While a request is pending, don't push obstacle jobs over this state.
    self.character:print("Цель переместилась, пересчитываю путь")
    self:request_path()
end

function Moving:clear_obstacles(position)
    local force = self.character.entity.force
    local entities = self.character.entity.surface.find_entities_filtered
        {
            position = self.character:get_position(),
            radius = self.character.entity.get_radius() + 0.5,
            collision_mask = self.character.entity.prototype.collision_mask.layers
        }

    local stand = false
    for k, entity in pairs(entities) do
        if entity.valid and entity ~= self.character.entity and entity.type ~= "cliff" then
            local neutral = entity.force.name == "neutral"
            if (neutral and (entity.type == "tree" or entity.type == "simple-entity"))
                or ((neutral or entity.force == force) and entity.to_be_deconstructed(force)) then
                stand = true
                self.character:mine(entity)
            elseif not neutral and entity.force ~= force and not force.get_friend(entity.force)
                and not force.get_cease_fire(entity.force) then
                stand = true
                self.character:attack(entity)
            end
        end
    end

    if stand then
        self.character.entity.walking_state = { walking = false, direction = self.character:get_direction_to(position) }
        return true
    end

    return false
end

function Moving:check_stuck()
    local node = self.path and self.path[self.path_tail or 1]
    if not node then return end

    if node == self.last_stuck_node then
        self:request_path()
    end

    self.last_stuck_node = node
end

function Moving:update()
    if self.tick_to_timeout and game.tick > self.tick_to_timeout then
        self:finish()
        return
    end


    self.character.entity.walking_state = { walking = false }

    if not self:valid_destination() then
        self:finish()
        return
    end

    if self.character:update_every_n_ticks(60) then
        self:check_stuck()
    end

    if self.character:update_every_n_ticks(100) then
        if self:check_path() then
            --Will return true if it checks and we are actually already in range.
            self:finish(true)
            return
        end
    end

    if not self.path then
        if self.character:distance(self.destination) <= (self.radius + 0.1) then
            self:finish(true)
            return
        end

        self:request_path()
        return
    end

    if not self.path_request_index then self:follow_path() end
end

function Moving:valid_destination()
    return not self.character:get_vehicle() and self.destination.valid ~= false
        and (not self.destination.surface or self.destination.surface == self.character.entity.surface)
end

function Moving:on_path_recieved(event)
    if not self:valid_destination() then
        self:finish()
        return
    end

    self.path_request_index = nil
    if event.try_again_later then self.retry_tick = game.tick + 30; return end
    self.retry_tick = nil
    self.character:print("Запрос пути завершён")
    local path = event.path
    self:clear_path()
    if not path then
        self.path = nil
        self.fail_count = self.fail_count + 1
        if self.fail_count > 3 then
            self:finish()
        end
        return
    end

    util.trim_path(path, self.character:get_position(), self:get_destination(), rect_dist)
    self.path = path
    self:render_path()
end

function Moving:on_script_path_request_finished(event)
    if event.name == defines.events.on_script_path_request_finished then
        if event.id == self.path_request_index then
            self:on_path_recieved(event)
        end
    end
end

return setmetatable(Moving, { __call = function(this, ...) return Moving.new(...) end })
