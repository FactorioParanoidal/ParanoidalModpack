-- Decides which locomotives of a train form MU pairs. Pure function of the train: no writes.
--
-- A pair is one locomotive facing the train front and one facing back, of the same base type
-- (and the same quality when quality changes power), inside one block. In "basic" mode a block is a
-- run of locomotives without wagons between them, in "advanced" mode the whole train is one block.
-- Locomotives that already are MU twins are paired first, so a stable train is never touched again.
local catalog = require("script.catalog")

local M = {}
local directions = {true, false}

function M.blocks(train, mode, carriages)
  local blocks, current = {}, nil
  for _, carriage in ipairs(carriages or train.carriages) do
    if carriage.type == "locomotive" then
      if not current then
        current = {}
        blocks[#blocks + 1] = current
      end
      current[#current + 1] = carriage
    elseif mode == "basic" then
      current = nil
    end
  end
  return blocks
end

-- Prefer the exact key across a wagon to an earlier single of a different quality.
local function reason(single, opposite)
  if opposite.keys[single.key] then return "apart" end
  if opposite.types[single.std] then return "quality" end
  return next(opposite.types) and "type" or nil
end

-- A planned pair is not an installed pair. During deferral or a partial replacement,
-- do not advertise the bonus or link a fuel group on the strength of one twin.
function M.has_pair(block)
  if #block < 2 then return false end
  local seen
  for _, locomotive in ipairs(block) do
    local std = catalog.std(locomotive.name)
    if std then
      local key = catalog.pair_key(std, locomotive)
      local front = locomotive.is_headed_to_trains_front
      if not seen then seen = {} end
      if seen[key] == not front then return true end
      seen[key] = front
    end
  end
  return false
end

-- Empty sides use read-only lists until a locomotive actually joins them.
local empty = {}
local function side()
  return {twins = empty, ordinary = empty}
end

-- Returns {
--   replace = array of {entity, name}: locomotives whose prototype must change,
--   labels  = unit_number -> {kind = "pair", bonus} | {kind = "single", reason},
--   linked  = true when the train has at least one installed pair,
-- }
function M.plan(train, mode, carriages)
  local replace, labels, linked = {}, {}, false
  carriages = carriages or train.carriages
  if mode == "off" or #carriages < 2 then
    for _, carriage in ipairs(carriages) do
      local std = carriage.type == "locomotive" and catalog.std(carriage.name)
      if std then replace[#replace + 1] = {entity = carriage, name = std} end
    end
    return {replace = replace, labels = labels, linked = false}
  end

  local singles, faces = {}, {}
  for _, block in ipairs(M.blocks(train, mode, carriages)) do
    local buckets, order = {}, {}
    for _, locomotive in ipairs(block) do
      local name = locomotive.name
      local std = catalog.base(name)
      if std then
        local key = catalog.pair_key(std, locomotive)
        local bucket = buckets[key]
        if not bucket then
          bucket = {std = std, key = key, front = side(), back = side()}
          buckets[key] = bucket
          order[#order + 1] = bucket
        end
        local front = locomotive.is_headed_to_trains_front
        local direction = front and bucket.front or bucket.back
        local kind = name == std and "ordinary" or "twins"
        local list = direction[kind]
        if list == empty then list = {}; direction[kind] = list end
        list[#list + 1] = locomotive
        faces[front] = true
      end
    end
    for _, bucket in ipairs(order) do
      local a, b = bucket.front, bucket.back
      local pairs_count = math.min(#a.twins + #a.ordinary, #b.twins + #b.ordinary)
      local installed = math.min(#a.twins, #b.twins)
      if installed > 0 then linked = true end
      local pair_label = installed > 0 and {kind = "pair", bonus = catalog.bonus(bucket.std)}
      for _, front in ipairs(directions) do
        local direction = front and a or b
        local twins, ordinary = direction.twins, direction.ordinary
        local twin_count = #twins
        for index = 1, twin_count + #ordinary do
          local locomotive = twins[index] or ordinary[index - twin_count]
          local paired = index <= pairs_count
          -- Membership in the first list already identifies the installed prototype.
          if paired ~= (index <= twin_count) then
            local name = paired and catalog.mu(bucket.std) or bucket.std
            replace[#replace + 1] = {entity = locomotive, name = name}
          end
          if index <= installed then
            labels[locomotive.unit_number] = pair_label
          elseif not paired then
            singles[#singles + 1] = {entity = locomotive, std = bucket.std, key = bucket.key, front = front}
          end
        end
      end
    end
  end

  -- A locomotive without a pair is marked only in a train that drives both ways.
  if #singles > 0 and faces[true] and faces[false] then
    local first = {[true] = {keys = {}, types = {}}, [false] = {keys = {}, types = {}}}
    for _, single in ipairs(singles) do
      local opposite = first[single.front]
      opposite.keys[single.key], opposite.types[single.std] = true, true
    end
    for _, single in ipairs(singles) do
      labels[single.entity.unit_number] = {kind = "single", reason = reason(single, first[not single.front])}
    end
  end
  return {replace = replace, labels = labels, linked = linked}
end

return M
