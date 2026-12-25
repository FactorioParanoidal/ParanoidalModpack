-- Interrupt the handcraft queue only at the existing character-switch boundary.
local M = {}

local replay, cancelling = {}, {}

function M.on_cancelled(event)
  local pending = cancelling[event.player_index]
  if pending and event.recipe.valid and event.recipe.name == pending.recipe then
    -- Nested cancellations of the same recipe cannot be attributed safely.
    pending.count = pending.count == nil and event.cancel_count or 0
  end
end

local function interrupted(player)
  if player.valid then player.print({"minime-misc.queue-interrupted"}) end
end

local function attached(player, body)
  return player.valid and player.connected and body and body.valid and player.character == body
end

-- A restored order is not a new order to promote in QueueToFrontLimited.
function M.is_replaying(index, recipe)
  local current = replay[index]
  return current ~= nil and current.recipe == recipe and attached(current.player, current.body)
end

local function restart(player, body, request)
  local index = player.index
  local previous = replay[index]
  replay[index] = {player = player, body = body, recipe = request.recipe}
  local ok, count = pcall(player.begin_crafting, request)
  replay[index] = previous
  if not ok then error(count, 0) end
  return count
end

-- A consumer can remove some of its prerequisites. It cannot change a
-- different direct order. Never follow a callback's new tail indefinitely.
local function same_orders(before, after)
  local j = #after
  for i = #before - 1, 1, -1 do
    local old = before[i]
    if not old.prerequisite then
      while j > 0 and after[j].prerequisite do j = j - 1 end
      if j == 0 or after[j].recipe ~= old.recipe or after[j].count ~= old.count then return false end
      j = j - 1
    end
  end
  while j > 0 and after[j].prerequisite do j = j - 1 end
  return j == 0
end

function M.capture(player, data, body)
  local queue = player.crafting_queue
  local head = queue and queue[1]
  if not head then return true end
  if data.crafting_queue or replay[player.index] then return false end
  local first = {body = body, progress = player.crafting_queue_progress,
                 recipe = head.recipe, prerequisite = head.prerequisite}
  local saved, index = {}, player.index
  while #queue > 0 do
    local item = queue[#queue]
    local pending = {recipe = item.recipe}
    cancelling[index] = pending
    player.cancel_crafting({index = item.index, count = item.count})
    cancelling[index] = nil
    if not attached(player, body) then interrupted(player); return false end
    local current = player.crafting_queue or {}
    if #current >= #queue or not same_orders(queue, current) then
      -- Preserve a confirmed direct cancellation even when another listener
      -- changed the prefix. Never infer it just from the old queue index.
      if not item.prerequisite and pending.count and pending.count > 0 and pending.count <= item.count then
        saved[item.index] = {recipe = item.recipe, count = pending.count}
      end
      interrupted(player)
      if next(saved) then
        data.crafting_queue = saved
        M.restore(player, data)
      end
      return false
    end
    if not item.prerequisite then saved[item.index] = {recipe = item.recipe, count = item.count} end
    queue = current
  end
  data.crafting_head, data.crafting_queue = first, saved
  return true
end

function M.restore(player, data)
  local saved, head = data.crafting_queue, data.crafting_head
  if not saved then return end
  local body = player.valid and player.character
  if not attached(player, body) or replay[player.index] then return end
  data.crafting_queue, data.crafting_head = nil, nil
  local keys = {}
  for key in pairs(saved) do keys[#keys + 1] = key end
  table.sort(keys)
  local same_body = head and head.body and head.body.valid and player.character == head.body
  local was_empty = player.crafting_queue_size == 0
  local short = 0
  for i, key in ipairs(keys) do
    local request = saved[key]
    -- A saved queue may outlive the mod that provided a recipe. Its inputs
    -- already went back to the character on cancellation.
    local started = prototypes.recipe[request.recipe] and restart(player, body, request) or 0
    if not attached(player, body) then interrupted(player); return end
    short = short + request.count - started
    if i == 1 and same_body and was_empty and started > 0 then
      local queue = player.crafting_queue
      local resumed = queue and queue[1]
      if resumed and resumed.recipe == head.recipe and resumed.prerequisite == head.prerequisite then
        player.crafting_queue_progress = head.progress
      end
    end
  end
  -- A failed admission is not a debit. Do not retry on a different body
  -- later or issue new ingredients over the native cancellation refund.
  if short > 0 then player.print({"minime-misc.queue-short", tostring(short)}) end
end

return M
