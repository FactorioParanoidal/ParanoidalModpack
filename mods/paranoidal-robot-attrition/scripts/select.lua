-- Default victim choice. A victim comes from the charging queues with the share the queues have in the load
-- of the network (waiting × queue_weight / load): a queue is drawn by its length, then a random logistic robot
-- waiting there. Otherwise, or when that queue holds only construction robots, a random flying logistic robot.
-- The full list of flying robots is fetched only when it is needed.
local shared = require("shared")

local random = math.random
local queue_weight = shared.queue_weight

local M = {}

-- Several draws from a large network: extend the cumulative lengths only as far
-- as a draw needs. An exact boundary still belongs to the queue on its left.
local function queue_index(ends, counts, r)
  local last = #ends
  local total = ends[last] or 0
  if r > total then
    repeat
      last = last + 1
      total = total + counts[last]
      ends[last] = total
    until total >= r
    return last
  end
  local first = 1
  while first < last do
    local mid = math.floor((first + last) / 2)
    if ends[mid] < r then first = mid + 1 else last = mid end
  end
  return first
end

local function from_queue(ctx, lists, ends)
  local r, counts, index = random(ctx.waiting), ctx.counts, 1
  if ends then
    index = queue_index(ends, counts, r)
  else
    while index < ctx.queued and r > counts[index] do
      r = r - counts[index]
      index = index + 1
    end
  end
  local list = lists[index]
  if not list then
    list = {}
    local robots = ctx.cells[index].to_charge_robots
    for i = 1, #robots do
      local robot = robots[i]
      if robot.valid and robot.type == "logistic-robot" then list[#list + 1] = robot end
    end
    lists[index] = list
  end
  if #list == 0 then return nil end
  return list[random(#list)]
end

function M.pick(ctx, count)
  local picked, seen = {}, count > 1 and {} or nil
  local lists, ends, flying
  local queue_share = ctx.load > 0 and ctx.waiting * queue_weight / ctx.load or 0
  for _ = 1, count do
    for _ = 1, 4 do -- a few attempts to find a robot not picked yet
      local robot
      if ctx.waiting > 0 and random() < queue_share then
        if not lists then
          lists = {}
          if count > 1 and ctx.queued >= 16 then ends = {} end
        end
        robot = from_queue(ctx, lists, ends)
      end
      if not robot then
        flying = flying or ctx.network.logistic_robots
        if #flying > 0 then robot = flying[random(#flying)] end
      end
      if robot and robot.valid then
        -- A single draw has no earlier pick to check, even on a retry.
        if not seen then picked[1] = robot; return picked end
        local id = robot.unit_number
        if not seen[id] then
          seen[id] = true
          picked[#picked + 1] = robot
          break
        end
      end
    end
  end
  return picked
end

return M
