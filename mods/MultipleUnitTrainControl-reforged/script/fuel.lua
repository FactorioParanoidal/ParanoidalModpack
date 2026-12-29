-- Shared fuel: in a train with at least one MU pair, locomotives linked to a pair even out their fuel
-- and their burnt results (empty batteries). Linked are all locomotives of a block that holds an
-- installed pair: the whole train in "advanced" mode, a run of locomotives without wagons in "basic" mode.
-- Only locomotives that burn the same fuel categories share with each other.
--
-- storage.linked: train id -> LuaTrain with at least one pair; fuel_next points to the next train to serve.
-- Each linked train is balanced about once per CYCLE ticks; the handler runs every PERIOD ticks.
local planner = require("script.planner")

local M = {PERIOD = 60}
local CYCLE = 300

local signature = require("script.fuel-categories")

-- Evens out every item (name and quality) over the inventories. Items move only when the target
-- accepts them, so nothing is lost; a full target simply keeps less.
local function move_fuel(from, to, item, limit)
  local moved = 0
  local last = to.supports_bar() and to.get_bar() - 1 or #to
  for i = 1, #from do
    local source = from[i]
    if source.valid_for_read and source.name == item.name and source.quality.name == item.quality then
      -- Top up compatible stacks first. Never recreate an item from the count key.
      for pass = 1, 2 do
        for j = 1, last do
          if not source.valid_for_read or moved == limit then break end
          local dest = to[j]
          if (pass == 2 and not dest.valid_for_read) or (pass == 1 and dest.valid_for_read and
              dest.name == source.name and dest.quality == source.quality and dest.health == source.health) then
            local before = source.count
            dest.transfer_stack(source, math.min(limit - moved, before))
            moved = moved + (before - (source.valid_for_read and source.count or 0))
          end
        end
      end
      if moved == limit then break end
    end
  end
  return moved
end

local no_extras = {}
local function balance(inventories)
  local count = #inventories
  if count < 2 then return end
  -- First-seen order plus a lookup by name/quality. Each row stores its
  -- counts by inventory index, so ranking and transfers need no string keys.
  local items = {}
  for i, inventory in ipairs(inventories) do
    for _, item in pairs(inventory.get_contents()) do
      local key = #item.name .. ":" .. item.name .. item.quality
      local row = items[key]
      if not row then
        row = {name = item.name, quality = item.quality, total = 0}
        items[key] = row
        items[#items + 1] = row
      end
      row[i] = (row[i] or 0) + item.count
      row.total = row.total + item.count
    end
  end
  for _, item in ipairs(items) do
    local share = math.floor(item.total / count)
    -- If every inventory has floor(total/count) or one more, ranking would
    -- assign each remainder to its current owner: no transfer is possible.
    local settled = true
    for i = 1, count do
      local have = item[i] or 0
      if have < share or have > share + 1 then settled = false; break end
    end
    if settled then goto next_item end
    local extra = item.total - share * count
    local want = no_extras
    if extra > 0 then
      want = {}
      -- Only a remainder depends on the ranking. Preserve inventory order on ties.
      local order = {}
      for i = 1, count do order[i] = i end
      table.sort(order, function(a, b)
        local held_a, held_b = item[a] or 0, item[b] or 0
        if held_a ~= held_b then return held_a > held_b end
        return a < b
      end)
      for rank = 1, extra do want[order[rank]] = share + 1 end
    end
    local first = 1
    for receiver = 1, count do
      local need = (want[receiver] or share) - (item[receiver] or 0)
      if need > 0 then
        -- A filtered slot or a partially worn stack can reject one donor but not
        -- the next. Advance the shared prefix only past exhausted donors.
        for donor = first, count do
          local spare = (item[donor] or 0) - (want[donor] or share)
          if spare > 0 then
            local moved = move_fuel(inventories[donor], inventories[receiver], item, math.min(need, spare))
            item[donor] = item[donor] - moved
            item[receiver] = (item[receiver] or 0) + moved
            need, spare = need - moved, spare - moved
          end
          if donor == first and spare <= 0 then first = first + 1 end
          if need == 0 then break end
        end
      end
    end
    ::next_item::
  end
end

function M.balance_train(train, mode, carriages)
  for _, block in ipairs(planner.blocks(train, mode, carriages)) do
    if planner.has_pair(block) then
      local groups, order = {}, {}
      for _, locomotive in ipairs(block) do
        local burner = locomotive.burner
        if burner then
          local key = signature(locomotive.prototype)
          -- Unknown or empty category lists do not establish compatibility.
          if not key or key == "" then key = locomotive.unit_number end
          local group = groups[key]
          if not group then
            group = {fuel = {}, burnt = {}}
            groups[key] = group
            order[#order + 1] = group
          end
          local inventory = burner.inventory
          if inventory and inventory.valid and #inventory > 0 then group.fuel[#group.fuel + 1] = inventory end
          local burnt = burner.burnt_result_inventory
          if burnt and burnt.valid and #burnt > 0 then
            group.burnt[#group.burnt + 1] = burnt
          end
        end
      end
      for _, group in ipairs(order) do
        balance(group.fuel)
        balance(group.burnt)
      end
    end
  end
end

local function linked_count()
  if storage.linked_count == nil then storage.linked_count = table_size(storage.linked) end
  return storage.linked_count
end

function M.link(train)
  local id = train.id
  if not storage.linked[id] then storage.linked_count = linked_count() + 1 end
  storage.linked[id] = train
end

function M.unlink(id)
  if id and storage.linked[id] then
    storage.linked_count = linked_count() - 1
    -- Keep the successor before removing a cursor. Constant train ID churn
    -- at a busy junction must not keep restarting the pool from the front.
    if storage.fuel_next == id or storage.fuel_cursor == id then
      storage.fuel_next = next(storage.linked, id)
      storage.fuel_cursor = nil
    end
    storage.linked[id] = nil
  end
end

-- on_nth_tick(PERIOD) handler; mode_of(force) gives the current MU mode of a force.
function M.tick(mode_of)
  local linked = storage.linked
  local total = linked_count()
  if total == 0 then return end
  local id = storage.fuel_next
  local last = storage.fuel_cursor -- old saves stored the last train visited
  if last and linked[last] then id = next(linked, last) end
  storage.fuel_cursor = nil
  if not id or not linked[id] then id = next(linked) end
  local first, stale = id, nil
  for _ = 1, math.min(total, math.ceil(total * M.PERIOD / CYCLE)) do
    if not id then break end
    local train = linked[id]
    if train.valid then
      local carriages = train.carriages
      local mode = carriages[1] and mode_of(carriages[1].force) or "off"
      if mode ~= "off" then M.balance_train(train, mode, carriages) end
    else
      stale = stale or {}
      stale[#stale + 1] = id
    end
    id = next(linked, id) or next(linked)
    if id == first then break end
  end
  storage.fuel_next = id
  if stale then for _, key in ipairs(stale) do M.unlink(key) end end
end

return M
