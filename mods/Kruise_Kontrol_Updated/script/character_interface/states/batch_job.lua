local Batch_job = {}

Batch_job.metatable = {__index = Batch_job}

function Batch_job.new(Character, job_type, entities, force_index, marked)
  local state =
  {
    type = "batch_job",
    character = Character,
    job_type = job_type,
    force_index = force_index or Character.entity.force.index,
    marked = marked,
    entities = entities
  }
  return setmetatable(state, Batch_job.metatable)
end

function Batch_job:finish()
  self.character:pop_state()
end


function Batch_job:get_next_target()

  -- A batch is a list of candidates, not a reservation. Recheck ownership,
  -- surface and the live order when each child hands control back.
  local target, remaining = self.target, self.entities
  local count, length = 0, #remaining
  local body, job = self.character.entity, self.job_type
  self.force_index = self.force_index or body.force.index
  if body.force.index ~= self.force_index then return end
  for i = 1, length do
    local entity = remaining[i]
    if entity.valid and entity ~= target and entity.surface == body.surface then
      local allowed = entity.force == body.force
      if job == "mine" then
        allowed = (allowed or entity.force.name == "neutral") and (not self.marked or entity.to_be_deconstructed(body.force))
      elseif job == "upgrade" then
        allowed = allowed and entity.to_be_upgraded()
      elseif job == "fuel" then
        allowed = allowed and entity.burner ~= nil
      elseif job == "attack" then
        allowed = entity.force ~= body.force and not body.force.get_friend(entity.force) and not body.force.get_cease_fire(entity.force)
      end
      if allowed then
        count = count + 1
        remaining[count] = entity
      end
    end
  end
  for i = length, count + 1, -1 do remaining[i] = nil end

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