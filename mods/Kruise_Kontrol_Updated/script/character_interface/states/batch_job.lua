local Batch_job = {}

Batch_job.metatable = {__index = Batch_job}

function Batch_job.new(Character, job_type, entities, force_index)
  local state =
  {
    type = "batch_job",
    character = Character,
    job_type = job_type,
    force_index = force_index,
    entities = entities
  }
  return setmetatable(state, Batch_job.metatable)
end

function Batch_job:finish()
  self.character:pop_state()
end


function Batch_job:get_next_target()

  -- Rebuild a compact list without the finished target and invalid entities.
  local target = self.target
  local remaining = {}
  local count = 0
  local body = self.character.entity
  local upgrading = self.job_type == "upgrade"
  if upgrading then
    self.force_index = self.force_index or body.force.index
    if body.force.index ~= self.force_index then return end
  end
  for _, entity in pairs (self.entities) do
    if entity.valid and entity ~= target and (not upgrading or
        (entity.force.index == self.force_index and entity.surface == body.surface and entity.to_be_upgraded())) then
      count = count + 1
      remaining[count] = entity
    end
  end
  self.entities = remaining

  if count == 0 then
    return
  end

  return self.character.entity.surface.get_closest(self.character:get_position(), remaining)
end

function Batch_job:update()

  self.target = self:get_next_target()
  if not self.target then
    self:finish()
    return
  end

  if self.job_type == "fuel" then
    self.character:fuel_entity(self.target)
  elseif self.job_type == "build" then
    self.character:build_ghost(self.target)
  elseif self.job_type == "mine" then
    self.character:mine(self.target, -1)
  elseif self.job_type == "attack" then
    self.character:attack(self.target)
  elseif self.job_type == "repair" then
    self.character:repair(self.target)
  elseif self.job_type == "upgrade" then
    self.character:upgrade(self.target, self.force_index)
  else
    error("Неизвестный тип пакетного задания "..self.job_type)
  end


end

return setmetatable(Batch_job, {__call = function(this, ...) return Batch_job.new(...) end})