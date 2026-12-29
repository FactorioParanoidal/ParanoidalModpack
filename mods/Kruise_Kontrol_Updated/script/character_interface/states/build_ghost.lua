local Build_ghost = {}

Build_ghost.metatable = { __index = Build_ghost }

function Build_ghost.new(Character, target)
    return setmetatable({ type = "build_ghost", character = Character, target = assert(target) }, Build_ghost.metatable)
end

function Build_ghost:step_aside(box)
    local character, entity = self.character, self.character.entity
    if self.stepped_aside then return false end
    self.stepped_aside = true
    local function try(x, y)
        if not entity.surface.can_place_entity { name = entity.name, position = { x, y } } then return false end
        self.approach_result = nil
        return character:approach({ x, y }, 0.25)
    end
    for _, x in ipairs { box.left_top.x - 1, box.right_bottom.x + 1 } do
        for y = box.left_top.y - 1, box.right_bottom.y + 1 do
            if try(x, y) then return true end
        end
    end
    for _, y in ipairs { box.left_top.y - 1, box.right_bottom.y + 1 } do
        for x = box.left_top.x - 1, box.right_bottom.x + 1 do
            if try(x, y) then return true end
        end
    end
    return false
end

function Build_ghost:clear_obstacles()
    local character, target = self.character, self.target
    if not target.valid or target.type ~= "entity-ghost" or self.cleared_obstacles then return false end
    local force = character.entity.force
    if target.force ~= force or target.surface ~= character.entity.surface then return false end
    local box = target.bounding_box
    local mask = target.ghost_prototype.collision_mask.layers
    local entities = target.surface.find_entities_filtered { area = box, collision_mask = mask }
    if #entities == 0 then
        local extended = { { box.left_top.x - 1, box.left_top.y - 1 }, { box.right_bottom.x + 1, box.right_bottom.y + 1 } }
        entities = target.surface.find_entities_filtered { area = extended, collision_mask = mask, to_be_deconstructed = true }
    end
    local in_the_way = false
    for _, entity in ipairs(entities) do
        if entity.type == "cliff" then return false end
        if entity == character.entity then in_the_way = true end
    end
    if in_the_way then return self:step_aside(box) end
    self.cleared_obstacles = true
    local found = false
    for _, entity in ipairs(entities) do
        if entity.valid and entity ~= target and entity.minable then
            local neutral = entity.force.name == "neutral"
            if (neutral and (entity.type == "tree" or entity.type == "simple-entity"))
                or ((neutral or entity.force == force) and entity.to_be_deconstructed(force)) then
                character:mine(entity)
                found = true
            end
        end
    end
    return found
end

function Build_ghost:update()
    local character, target = self.character, self.target
    local body = character.entity
    if not target.valid or target.surface ~= body.surface or target.force ~= body.force
        or (target.type ~= "entity-ghost" and target.type ~= "tile-ghost") or target.to_be_deconstructed(body.force) then
        character:pop_state()
        return
    end

    local item, searching = character:placement_item(self, target.ghost_prototype.items_to_place_this, target.quality.name)
    if not item then
        if not searching then character:pop_state() end
        return
    end
    local distance = character:get_build_distance()
    if character:distance(target) > distance then
        if not character:approach(target, distance - target.get_radius() - 0.5) then character:pop_state() end
        return
    end

    character:look_at(target)
    if target.type == "entity-ghost" and not self.cleared_trees then
        self.cleared_trees = true
        local trees = target.surface.find_entities_filtered {
            type = "tree", force = "neutral", position = target.position, radius = target.get_radius(), to_be_deconstructed = false
        }
        for _, tree in ipairs(trees) do character:mine(tree) end
        if #trees > 0 then return end
    end

    local revived = character:with_item_payment(item, function(paid)
        if not target.valid or target.force ~= body.force or target.surface ~= body.surface
            or target.quality.name ~= item.quality or target.to_be_deconstructed(body.force) then return end
        local tile = target.type == "tile-ghost"
        local tags = not tile and target.tags or nil
        -- The summary returned by revive has no instance data. Reserve a native
        -- slot per ground stack plus room for a displaced tile before committing.
        local box = target.bounding_box
        local count = target.surface.count_entities_filtered{
            area = {{box.left_top.x - 1, box.left_top.y - 1}, {box.right_bottom.x + 1, box.right_bottom.y + 1}},
            type = "item-entity", limit = 65535,
        }
        if count >= 65535 then return end
        local displaced = game.create_inventory(count + 1)
        local overflow, entity = target.revive{overflow = displaced, raise_revive = tile}
        if entity and entity.valid then
            if paid and paid.health < 1 and entity.health and entity.health > 0 then
                entity.health = math.min(entity.health, math.max(1, paid.health * entity.max_health))
            end
            script.raise_script_revive{entity = entity, tags = tags}
        end
        return overflow or entity, displaced
    end)
    if character.state_stack[1] ~= self then return end
    if revived then
        character:pop_state(true)
        character:wait(5)
    elseif not target.valid or not self:clear_obstacles() then
        character:pop_state()
    end
end

return setmetatable(Build_ghost, { __call = function(this, ...) return Build_ghost.new(...) end })
