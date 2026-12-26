local Mining = {}

Mining.metatable = {__index = Mining}

function Mining.new(Character, target, amount)
  local state =
  {
    type = "mining",
    character = Character,
    target = target or error("Нет цели для добычи?"),
    owner_force = target.force,
    marked = target.to_be_deconstructed(Character.entity.force),
    amount = amount or 1, --related to mining resources, how many times we want to mine it.
    progress = 0
  }
  return setmetatable(state, Mining.metatable)
end

function Mining:cleanup()
  self.character.entity.mining_state = {mining = false}
  if self.character.entity.selected == self.target then self.character.entity.clear_selected_entity() end
  self:release_selection()
end

function Mining:finish()
  self:cleanup()
  self.character:pop_state()
end

function Mining:get_selection_position()
  if self.selection_position then return self.selection_position end

  self.selection_position = self.target.position

  self.character.entity.update_selected_entity(self.target.position)
  if self.character.entity.selected == self.target then
    return true
  end

  local box = self.target.selection_box

  for i, x in pairs({box.left_top.x, box.right_bottom.x}) do
    for j, y in pairs({box.left_top.y, box.right_bottom.y}) do
      local position = {x, y}
      self.character.entity.update_selected_entity(position)
	  self.character.entity.selected = self.target
      if self.character.entity.selected == self.target then
        self.selection_position = position
        return true
      end
    end
  end

  return false

end

function Mining:release_selection()
  local player = self.selection_owner or self.character.player
  if self.entity_selection_setting == false and player and player.valid and not player.game_view_settings.update_entity_selection then
    player.game_view_settings.update_entity_selection = self.previous_selection ~= false
  end
  self.selection_owner, self.previous_selection, self.entity_selection_setting = nil, nil, nil
end

function Mining:update_player_entity_setting(bool)
  -- Mining an obstacle must not lock selection on the player's map.
  local player = self.character.player
  if bool or not (player and player.valid and player.controller_type == defines.controllers.character) then
    if self.entity_selection_setting == false then self:release_selection() end
    return
  end
  if self.entity_selection_setting == false then return end
  self.selection_owner = player
  self.previous_selection = player.game_view_settings.update_entity_selection
  self.entity_selection_setting = false
  player.game_view_settings.update_entity_selection = false
end

local prototype_minable = function(prototype)
  local properties = prototype.mineable_properties
  return properties.minable and not properties.required_fluid
end

function Mining:update()
  local body = self.character.entity
  if not self.target.valid or self.target.surface ~= body.surface
    or (self.owner_force and self.target.force ~= self.owner_force)
    or (self.target.force ~= body.force and self.target.force.name ~= "neutral")
    or (self.marked and not self.target.to_be_deconstructed(body.force)) then
    self:finish()
    return
  end

  if self.prototype_minable == nil then
    self.prototype_minable = prototype_minable(self.target.prototype) and true or false
  end

  if not (self.prototype_minable and self.target.minable) then
    --We cannot mine it
    self:finish()
    return
  end

  if not self.character:can_reach_entity(self.target) then
    --We are out of range, move to range
    self:update_player_entity_setting(true)
    if not self.character:approach(self.target, self.character:get_mining_distance(self.target.type) - self.target.get_radius()) then
      self:finish()
    end
    return
  end

  if not self:get_selection_position() then
    self:finish()
    return
  end


  self.approach_result = nil
  self:update_player_entity_setting(false)
  self.character.entity.mining_state = {mining = true, position = self.selection_position}

  if self.progress > self.character:get_mining_progress() then
    --Our progress is higher than the current, which means we must have mined a piece
    self.amount = self.amount - 1
    if self.amount == 0 then
      self:finish()
      return
    end
  end

  self.progress = self.character:get_mining_progress()
end

return setmetatable(Mining, {__call = function(this, ...) return Mining.new(...) end})