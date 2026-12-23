local Upgrade = {}

Upgrade.metatable = { __index = Upgrade }

function Upgrade.new(Character, target, force_index)
    return setmetatable({ type = "upgrade", character = Character, target = assert(target),
        force_index = force_index or Character.entity.force.index }, Upgrade.metatable)
end

function Upgrade:update()
    local character, target = self.character, self.target
    local body = character.entity
    self.force_index = self.force_index or body.force.index
    if not target.valid or target.surface ~= body.surface or target.force.index ~= self.force_index or
        body.force.index ~= self.force_index or target.to_be_deconstructed(body.force) then
        character:pop_state()
        return
    end

    local prototype, quality = target.get_upgrade_target()
    if not (prototype and quality) then
        character:pop_state()
        return
    end
    if self.upgrade_name ~= prototype.name or self.upgrade_quality ~= quality.name then
        self.upgrade_name, self.upgrade_quality = prototype.name, quality.name
        self.searched_placement_items = nil
    end

    local item, searching = character:placement_item(self, prototype.items_to_place_this, quality.name)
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
    local created = character:with_item_payment(item, function(paid)
        if not target.valid or target.surface ~= body.surface or target.force ~= body.force
            or target.to_be_deconstructed(body.force) then return end
        local current, current_quality = target.get_upgrade_target()
        if not current or current.name ~= self.upgrade_name or not current_quality
            or current_quality.name ~= self.upgrade_quality then return end
        local condition = paid and paid.health or 1
        local replacement = target.surface.create_entity {
            name = prototype.name,
            position = target.position,
            force = self.force_index,
            direction = target.direction,
            player = character.entity.player,
            fast_replace = true,
            item = paid,
            quality = quality.name,
            type = target.type == "underground-belt" and target.belt_to_ground_type or nil
        }
        if not replacement then return end
        if replacement.valid then
            if condition < 1 and replacement.health and replacement.health > 0 then
                replacement.health = math.min(replacement.health, math.max(1, condition * replacement.max_health))
            end
            script.raise_script_built{entity = replacement}
        end
        -- A subscriber may immediately replace or remove the paid entity.
        return replacement
    end)
    if character.state_stack[1] == self then
        character:pop_state(created ~= nil)
        if created then character:wait(15) end
    end
end

return setmetatable(Upgrade, { __call = function(this, ...) return Upgrade.new(...) end })
