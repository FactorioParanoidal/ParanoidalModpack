-- Ordered slots for the work queue and each deferred belt pass. Most removals
-- advance the head. Only a removal behind a waiting entry needs a skip link.
-- Dense arrays from older saves work directly; no conversion during on_load.
local queue = {}

function queue.first(q) return q[q.head or 1] end
function queue.last(q) return q[q.tail or #q] end

function queue.push(q, item)
  local index = (q.tail or #q) + 1
  q[index], q.tail = item, index
end

local function following(q, i)
  return q.skip and q.skip[i] or i + 1
end

-- Use as `for i, item in queue.items, q do ... end`. The tail stays live:
-- listeners may append more work synchronously during a belt pass.
function queue.items(q, previous)
  local i = previous and following(q, previous) or q.head or 1
  local item = q[i]
  if item then return i, item end
end

-- The caller stops iterating on removal. Never move or copy a job: the
-- cancellation indexes and a synchronous rebuild can reference the same job.
function queue.remove(q, i, previous)
  local tail = q.tail or #q
  if i == tail then
    q.tail = previous
    if not previous then q.head, q.skip = nil, nil
    elseif q.skip then q.skip[previous] = nil end
  else
    q.tail = tail
    local successor = following(q, i)
    if previous then
      if not q.skip then q.skip = {} end
      q.skip[previous] = successor
    else
      q.head = successor
    end
  end
  if q.skip then q.skip[i] = nil end
  q[i] = nil
end

return queue
