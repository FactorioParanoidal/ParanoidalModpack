-- FIFO of paid deployments. Same-kind runs are compressed, but only when
-- adjacent and of exactly the same recipe quality (including defect grades).
-- Old saves have a dense list of {name, quality}; each such row counts as one.
local shared = require("lib.shared")
local custody = require("script.custody")
local droids = require("script.droids")
local queue = {}

function queue.size(record)
  return record.pending_count or #record.pending
end

local function prepare(record)
  if record.pending_count then return end
  record.pending_first, record.pending_last = 1, #record.pending
  record.pending_count = record.pending_last
end

function queue.append(record, unit, quality, count)
  if not unit or count <= 0 then return end
  prepare(record)
  local index = record.pending_last
  local tail = record.pending[index]
  if tail and tail[1] == unit and tail[2] == quality then
    tail[3] = (tail[3] or 1) + count
  else
    index = index + 1
    record.pending[index] = {unit, quality, count}
    record.pending_last = index
  end
  record.pending_count = record.pending_count + count
end

-- A removed optional kind cannot deploy, but its paid run still belongs to
-- this machine and is included in pending_count. Skip only missing kinds,
-- never a valid droid waiting for its garrison or a free spawn position.
function queue.front(record)
  local row = record.pending[record.pending_first or 1]
  while row and not droids.is_droid[row[1]] do
    prepare(record)
    local parked = record.unavailable or {}
    record.unavailable = parked
    parked[#parked + 1] = row
    record.pending[record.pending_first] = nil
    record.pending_first = record.pending_first + 1
    row = record.pending[record.pending_first]
    if not row then
      -- Reuse the consumed range even if an unavailable run waits indefinitely.
      record.pending_first, record.pending_last = #parked + 1, #parked
    end
  end
  return row
end

-- Restore the paid prefix before a content change is reconciled or the
-- machine is retired. pending_count already includes these rows.
function queue.resume(record)
  local parked = record.unavailable
  if not parked then return end
  local first = record.pending_first - #parked
  for i, row in ipairs(parked) do record.pending[first + i - 1] = row end
  record.pending_first, record.unavailable = first, nil
end

-- Consume only after successful creation, before raising any integration events.
function queue.consume(record)
  prepare(record)
  local first = record.pending_first
  local row = record.pending[first]
  if (row[3] or 1) > 1 then
    row[3] = row[3] - 1
  else
    record.pending[first] = nil
    record.pending_first = first + 1
  end
  record.pending_count = record.pending_count - 1
  if record.pending_count == 0 then
    record.pending_first, record.pending_last = 1, 0
  end
end

function queue.spill(record, number, force_index)
  if queue.size(record) == 0 then return end
  local surface = record.surface
  local origin = {unit_number = number, force_index = force_index, position = record.position,
    surface_index = surface and surface.valid and surface.index or record.surface_index}
  prepare(record)
  queue.resume(record)
  local rows, first, last = record.pending, record.pending_first, record.pending_last
  record.pending, record.pending_first, record.pending_last, record.pending_count = {}, 1, 0, 0
  for i = first, last do
    local row = rows[i]
    local unit, quality, amount = row[1], row[2], row[3] or 1
    if not (quality and prototypes.quality[quality]) then quality = "normal" end
    custody.spill(surface, origin, {name = unit, quality = quality, count = amount})
    if unit == "droid-miner" and prototypes.item[shared.miner_mine] then
      custody.spill(surface, origin, {name = shared.miner_mine, quality = quality, count = amount * shared.miner_mines})
    end
  end
end

return queue
