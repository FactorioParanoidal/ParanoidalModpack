local display = require("fli/display")
local picker = require("fli/fli_gui")
local indicators = {}

-- Keep the compatibility hook's original list contract; freeze its result before
-- registering engine filters so lookup and subscriptions agree.
flientities = {"fluid-level-indicator", "fluid-level-indicator-straight"}
require("compatibility/com_control")
local supported = {}
indicators.filters = {}
for _, name in ipairs(flientities) do
  supported[name] = true
  indicators.filters[#indicators.filters + 1] = {filter = "name", name = name}
end

function indicators.supports(entity)
  return entity and entity.valid and supported[entity.name]
end

function indicators.valid_mode(mode)
  return mode == 1 or mode == 2 or mode == 3
end

-- A circular list keeps the next visit stable when the last visited entity is
-- removed. Building adds at the tail; removing the head advances to its successor.
local function link(id)
  local links, head = storage.fli_links, storage.fli_next
  local node = {next = id, prev = id}
  if head then
    local tail = links[head].prev
    node.next, node.prev = head, tail
    links[tail].next, links[head].prev = id, id
  else
    storage.fli_next = id
  end
  links[id] = node
  storage.fli_count = storage.fli_count + 1
  return node
end

function indicators.remove(id)
  local links = storage.fli_links
  local node = links and links[id]
  if not node then return end
  if node.next == id then
    storage.fli_next = nil
  else
    links[node.prev].next, links[node.next].prev = node.next, node.prev
    if storage.fli_next == id then storage.fli_next = node.next end
  end
  links[id], storage.flis[id], storage.flitype[id] = nil, nil, nil
  storage.fli_count = storage.fli_count - 1
  display.clear(node)
  if next(storage.fli_open) then picker.refresh(id) end
end

local function set_mode(id, entity, mode)
  if storage.flitype[id] == mode then return end
  storage.flitype[id] = mode
  display.update(storage.fli_links[id], entity, mode)
  picker.refresh(id)
end

function indicators.set(entity, mode)
  if not (indicators.supports(entity) and indicators.valid_mode(mode)) then return end
  local id = entity.unit_number
  if id and storage.flis[id] == entity then set_mode(id, entity, mode) end
end

local function add(entity, mode)
  local id = entity.unit_number
  if not id then return end
  if storage.flis[id] == entity then
    if indicators.valid_mode(mode) then set_mode(id, entity, mode) end
    return
  end
  if storage.fli_links[id] then indicators.remove(id) end
  local node = link(id)
  storage.flis[id] = entity
  storage.flitype[id] = indicators.valid_mode(mode) and mode or 1
  script.register_on_object_destroyed(entity)
  display.update(node, entity, storage.flitype[id])
end

function indicators.rebuild()
  local old_modes = storage.flitype or {}
  local old_open = storage.fli_open or {}
  rendering.clear(script.mod_name)
  storage.flis, storage.flitype, storage.fli_links = {}, {}, {}
  storage.fli_next, storage.fli_count, storage.fli_open = nil, 0, {}
  -- Retire the pre-ring parallel rendering tables only after remembering modes.
  storage.flitexts, storage.flidig1, storage.flidig10, storage.flidig100, storage.flidigpc = nil, nil, nil, nil, nil
  storage.fliindex, storage.flishown, storage.fli_attached_targets, storage.currentfliunitnumber = nil, nil, nil, nil
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered{name = flientities}) do
      add(entity, old_modes[entity.unit_number])
    end
  end
  for _, player in pairs(game.players) do
    local entity = storage.flis[old_open[player.index]]
    if entity and player.opened == entity then picker.open(player, entity) else picker.close(player) end
  end
end

function indicators.ensure()
  -- Same mod version, older local save: on_configuration_changed need not fire.
  if not storage.fli_links then indicators.rebuild() end
end

function indicators.place(entity, mode)
  if not indicators.supports(entity) then return end
  indicators.ensure()
  add(entity, mode)
end

function indicators.update(limit)
  indicators.ensure()
  if storage.fli_count == 0 or #game.connected_players == 0 then return end
  local links, entities, modes = storage.fli_links, storage.flis, storage.flitype
  for _ = 1, math.min(limit, storage.fli_count) do
    local id = storage.fli_next
    local node, entity = links[id], entities[id]
    storage.fli_next = node.next
    if entity and entity.valid then
      display.update(node, entity, modes[id])
    else
      indicators.remove(id)
    end
  end
end

return indicators
