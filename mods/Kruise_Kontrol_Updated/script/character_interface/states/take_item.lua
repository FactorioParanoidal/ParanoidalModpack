local Take_item = {}

Take_item.metatable = {__index = Take_item}

function Take_item.new(Character, target, name, count)
  local state =
  {
    type = "take_item",
    character = Character,
    target = target or error("Нет цели?"),
    name = name,
    count = count
  }
  return setmetatable(state, Take_item.metatable)
end

function Take_item:fail()
  self.character:pop_state()
end

function Take_item:succeed()
  self.character:pop_state()
end

function Take_item:update()
  local body = self.character.entity
  if not self.target.valid or self.target.force ~= body.force or self.target.surface ~= body.surface
    or not prototypes.item[self.name] then
    self:fail()
    return
  end

  if not self.character:can_reach_entity(self.target) then
    --We are out of range, move to range
    if not self.character:approach(self.target, self.character:get_reach_distance() - self.target.get_radius() - 0.5) then
      self:fail()
    end
    return
  end

  -- we are in range of the pickup target
  self.character:look_at(self.target)

  local inventory = self.target.get_output_inventory()
  if not inventory then
    self:fail()
    return
  end

  local stack = inventory.find_item_stack{name = self.name, quality = "normal"}
  if not stack then
    self:fail()
    return
  end

  local count = self.character:take_item_stack(stack, self.count, self.target)
  if count == 0 then
    self:fail()
    return
  end
  self.count = self.count - count

  if self.count <= 0 then
    self:succeed()
    self.character:print("Предмета уже достаточно: "..self.name)
  end


end

return setmetatable(Take_item, {__call = function(this, ...) return Take_item.new(...) end})