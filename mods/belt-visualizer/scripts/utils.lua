local utils = {}

-- Normalizes an item reference (string, prototype, ItemFilter or ItemIDAndQualityIDPair) to its name
---@return string?
function utils.get_item_name(item)
    if item == nil then return end
    if type(item) == "string" then return item end
    local name = item.name
    if type(name) == "string" then return name end
    if name then return name.name end
end

local function quality_name(quality)
    return type(quality) == "string" and quality or (quality and quality.name)
end

-- Paranoidal's defect grades and normal all have level 0. Keep negative
-- grades below normal and use the engine's prototype sequence only to break
-- ties among otherwise indistinguishable levels from other mods.
local quality_order = {}
do
    local qualities = {}
    for name, prototype in pairs(prototypes.quality) do
        local defect = tonumber(name:match("^ic%-defect%-(%d+)$"))
        qualities[#qualities + 1] = {name = name, grade = defect and -defect or prototype.level, sequence = #qualities + 1}
    end
    table.sort(qualities, function(a, b)
        if a.grade ~= b.grade then return a.grade < b.grade end
        return a.sequence < b.sequence
    end)
    for index, entry in ipairs(qualities) do quality_order[entry.name] = index end
end

function utils.matches_item_filter(filter, name, quality)
    if type(filter) == "string" then return name == filter and quality == "normal" end
    local wanted_name = utils.get_item_name(filter)
    if wanted_name and wanted_name ~= name then return false end
    local wanted = quality_name(filter.quality)
    if not wanted then return true end
    local comparator = filter.comparator or "="
    if comparator == "=" then return quality == wanted end
    if comparator == "≠" or comparator == "!=" then return quality ~= wanted end
    local a, b = quality_order[quality], quality_order[wanted]
    if not (a and b) then return false end
    if comparator == ">" then return a > b end
    if comparator == "<" then return a < b end
    if comparator == "≥" or comparator == ">=" then return a >= b end
    if comparator == "≤" or comparator == "<=" then return a <= b end
    return false
end

---@param player LuaPlayer
---@return string?, string?
function utils.get_cursor_item(player)
    local cursor = player.cursor_stack
    if cursor and cursor.valid_for_read then
        return cursor.name, cursor.quality.name
    end

    local ghost = player.cursor_ghost
    if ghost then return utils.get_item_name(ghost), quality_name(ghost.quality) or "normal" end
end

---@param entity LuaEntity
---@return string
function utils.get_belt_type(entity)
    local kind = entity.type
    return kind == "entity-ghost" and entity.ghost_type or kind
end

function utils.can_visit(data, entity)
    return entity and entity.valid and entity.unit_number and (data.ghost or entity.type ~= "entity-ghost")
        and (not data.force_index or data.force_index == entity.force_index)
end

-- Traversal and event invalidation must search the same footprint.
-- bounding_box is in world coordinates, including warehouse rotation.
function utils.find_loaders(container)
    local box = container.bounding_box
    local lt, rb = box.left_top, box.right_bottom
    return container.surface.find_entities_filtered{
        area = {{lt.x - 2, lt.y - 2}, {rb.x + 2, rb.y + 2}},
        type = {"loader", "loader-1x1"}, force = container.force,
    }
end

function utils.empty_check(type)
    return type == "splitter" and {left = {{}, {}}, right = {{}, {}}} or {{}, {}}
end

function utils.check_entity(data, unit_number, lane, path, sides)
    local checked = data.checked[unit_number]
    if sides then
        for side in pairs(sides) do
            checked[side][lane][path] = true
        end
    else
        checked[lane][path] = true
    end
end

return utils