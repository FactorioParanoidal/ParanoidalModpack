-- Interrupt the handcraft queue only at the existing character-switch boundary.
local M = {}

function M.capture(player, data, body)
  local queue = player.crafting_queue
  local head = queue and queue[1]
  if not head then return end
  data.crafting_head = {body = body, progress = player.crafting_queue_progress,
                       recipe = head.recipe, prerequisite = head.prerequisite}
  local saved = {}
  data.crafting_queue = saved
  -- Remove last first: auto-queued prerequisites return with their consumer.
  while queue and #queue > 0 do
    local item = queue[#queue]
    saved[item.index] = {recipe = item.recipe, count = item.count}
    player.cancel_crafting({index = item.index, count = item.count})
    -- Cancelling a consumer can also remove its prerequisites.
    queue = player.crafting_queue
  end
end

function M.restore(player, data)
  local saved, head = data.crafting_queue, data.crafting_head
  if not saved then return end
  data.crafting_queue, data.crafting_head = nil, nil
  local keys = {}
  for key in pairs(saved) do keys[#keys + 1] = key end
  table.sort(keys)
  local same_body = head and head.body and head.body.valid and player.character == head.body
  local was_empty = player.crafting_queue_size == 0
  for i, key in ipairs(keys) do
    local request = saved[key]
    -- A saved queue may outlive the mod that provided a recipe. Its inputs
    -- already went back to the character on cancellation.
    local started = prototypes.recipe[request.recipe] and player.begin_crafting(request) or 0
    if i == 1 and same_body and was_empty and started > 0 then
      local queue = player.crafting_queue
      local resumed = queue and queue[1]
      if resumed and resumed.recipe == head.recipe and resumed.prerequisite == head.prerequisite then
        player.crafting_queue_progress = head.progress
      end
    end
  end
end

return M
