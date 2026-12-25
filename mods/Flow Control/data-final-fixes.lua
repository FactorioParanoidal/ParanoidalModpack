-- Cursor fittings are made from the final ordinary pipe, not from an iron-pipe
-- template: material, fluid capacity, connections and graphics must survive R.
local copy = util.table.deepcopy
local shapes = {"elbow", "junction", "straight"}
local directions = {defines.direction.north, defines.direction.east,
  defines.direction.south, defines.direction.west}
local pictures = {
  elbow = {"corner_down_right", "corner_down_left", "corner_up_left", "corner_up_right"},
  junction = {"t_down", "t_left", "t_up", "t_right"},
  straight = {"straight_vertical", "straight_horizontal", "straight_vertical", "straight_horizontal"}
}
local ports = {elbow = {2, 3}, junction = {2, 3, 4}, straight = {1, 3}}
local picture_directions = {"north", "east", "south", "west"}
local inherited_fields = {
  "max_health", "resistances", "collision_box", "selection_box",
  "fast_replaceable_group", "corpse", "dying_explosion", "damaged_trigger_effect",
  "collision_mask", "heating_energy", "surface_conditions", "repair_speed_modifier",
  "healing_per_tick", "impact_category", "open_sound", "close_sound",
  "map_color", "friendly_map_color", "enemy_map_color", "se_allow_in_space"
}
local registry = {families = {}, items = {}}
local additions = {}

local function ordinary_connections(pipe)
  local connections = pipe.fluid_box and pipe.fluid_box.pipe_connections
  if not connections or #connections ~= 4 then return end
  local result = {}
  for _, connection in ipairs(connections) do
    local position = connection.position
    if (connection.connection_type and connection.connection_type ~= "normal")
      or connection.positions or connection.alt_position or connection.alt_direction
      or not position or (position[1] or position.x) ~= 0
      or (position[2] or position.y) ~= 0 then return end
    for i, direction in ipairs(directions) do
      if connection.direction == direction then
        if result[i] then return end
        result[i] = connection
      end
    end
  end
  for i = 1, 4 do if not result[i] then return end end
  if not pipe.pictures then return end
  for _, shape in ipairs(shapes) do
    for _, key in ipairs(pictures[shape]) do
      if not pipe.pictures[key] then return end
    end
  end
  return result
end

local function ordinary_item(item)
  if item.hidden or item.spoil_ticks or not item.place_result or not data.raw.pipe[item.place_result] then return false end
  for _, flag in pairs(item.flags or {}) do
    if flag == "only-in-cursor" then return false end
  end
  return true
end

local function family_available(base)
  for _, shape in ipairs(shapes) do
    local name = "flow-control-" .. base .. "-" .. shape
    if data.raw.item[name] or data.raw["storage-tank"][name] or not data.raw["storage-tank"]["pipe-" .. shape] then
      return false
    end
  end
  return true
end

local function mines_one(minable, base)
  if not minable then return false end
  if not minable.results then return minable.result == base and (minable.count or 1) == 1 end
  if #minable.results ~= 1 then return false end
  local result = minable.results[1]
  return (result.type or "item") == "item" and result.name == base and result.amount == 1
    and not result.amount_min and not result.amount_max and (result.probability or 1) == 1
    and not result.extra_count_fraction and not result.percent_spoiled
end

local names = {}
for name, item in pairs(data.raw.item) do
  if ordinary_item(item) then names[#names + 1] = name end
end
table.sort(names)

for _, base in ipairs(names) do
  local original_item = data.raw.item[base]
  local original = data.raw.pipe[original_item.place_result]
  local connections = ordinary_connections(original)
  if connections and not original.hidden and mines_one(original.minable, base) and family_available(base) then
    local family = {base}
    registry.items[base] = {base = base, shape = 0}
    for index, shape in ipairs(shapes) do
      local name = "flow-control-" .. base .. "-" .. shape
      local entity = copy(data.raw["storage-tank"]["pipe-" .. shape])
      entity.name = name
      entity.localised_name = {"flow-control-cursor." .. shape,
        original.localised_name or {"entity-name." .. original.name}}
      entity.localised_description = {"flow-control-cursor.description"}
      entity.minable = copy(original.minable)
      entity.placeable_by = {item = base, count = 1}
      entity.flags = {}
      for _, flag in ipairs(original.flags or {}) do
        if flag ~= "not-rotatable" and flag ~= "building-direction-8-way" and flag ~= "building-direction-16-way"
          and flag ~= "filter-directions" then entity.flags[#entity.flags + 1] = flag end
      end
      entity.next_upgrade = nil
      for _, key in ipairs(inherited_fields) do
        local value = original[key]
        if type(value) == "table" then value = copy(value) end
        entity[key] = value
      end
      entity.fluid_box = copy(original.fluid_box)
      entity.fluid_box.pipe_connections = {}
      for _, port in ipairs(ports[shape]) do
        local connection = copy(connections[port])
        connection.hide_connection_info = true
        entity.fluid_box.pipe_connections[#entity.fluid_box.pipe_connections + 1] = connection
      end
      entity.pictures.picture = {}
      for i, direction in ipairs(picture_directions) do
        entity.pictures.picture[direction] = copy(original.pictures[pictures[shape][i]])
      end
      -- Private cursor aliases also cover iron pipes: never normalize a player's
      -- separately crafted public fittings or change their existing mining option.
      local item = copy(original_item)
      item.name = name
      item.place_result = name
      item.localised_name = entity.localised_name
      item.localised_description = entity.localised_description
      item.hidden = true
      item.hidden_in_factoriopedia = true
      item.auto_recycle = false
      -- Physical 1:1 aliases, not disposable cursor tools or reserved stock.
      item.flags = {}
      for _, flag in ipairs(original_item.flags or {}) do
        if flag ~= "only-in-cursor" and flag ~= "primary-place-result" then
          item.flags[#item.flags + 1] = flag
        end
      end
      additions[#additions + 1] = item
      entity.hidden_in_factoriopedia = true
      additions[#additions + 1] = entity
      family[#family + 1] = name
      registry.items[name] = {base = base, shape = index}
    end
    registry.families[base] = family
  end
end
additions[#additions + 1] = {type = "mod-data", name = "flow-control-cursor", data = registry}
data:extend(additions)
