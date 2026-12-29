require("util")

local fh_util = {}

function fh_util.make_item_id(name, quality)
    return #name .. ":" .. name .. quality
end

local function item_identity(item, quality)
    if not item then
        return
    end
    local item_name = item
    if type(item) ~= "string" then
        if item.object_name and not item.valid then return end
        item_name = item.name
        if not item_name then
            return
        end
        if type(item_name) ~= "string" then
            item_name = item_name.name
        end
        if not (item.object_name and string.match(item.object_name, "Prototype$")) and item.quality and not quality then
            quality = item.quality
        end
    end
    local quality_name = type(quality) == "string" and quality or (quality or prototypes.quality.normal).name
    if type(item_name) ~= "string" or not prototypes.quality[quality_name] then return end
    return item_name, quality_name
end

function fh_util.canonize_item(item, quality)
    local name, grade = item_identity(item, quality)
    if not name then return end
    ---@class ItemWithQuality
    return { name = name, quality = grade }
end

function fh_util.add_item_to_table(items, item, quality)
    local name, grade = item_identity(item, quality)
    if not name then return end
    -- One immutable suggestion per exact identity, even with repeated slots.
    local id = fh_util.make_item_id(name, grade)
    if not items[id] then items[id] = { name = name, quality = grade } end
end

function fh_util.is_same_item(item1, item2)
    local name1, quality1 = item_identity(item1)
    local name2, quality2 = item_identity(item2)
    return name1 and name2 and name1 == name2 and quality1 == quality2
end

-- The panel selects a specific item and quality, not a range or an any-quality rule.
function fh_util.is_exact_item_filter(filter, item)
    if not filter then return false end
    if type(filter) ~= "string" and ((filter.type and filter.type ~= "item") or not filter.name or not filter.quality
        or (filter.comparator or "=") ~= "=") then return false end
    return not item or fh_util.is_same_item(filter, item)
end

function fh_util.get_effective_type(entity)
    local kind = entity.type
    return kind == "entity-ghost" and entity.ghost_type or kind
end

function fh_util.get_effective_name(entity)
    return entity.type == "entity-ghost" and entity.ghost_name or entity.name
end

function fh_util.get_effective_prototype(entity)
    return entity.type == "entity-ghost" and entity.ghost_prototype or entity.prototype
end

return fh_util
