-- The split selector lists the prototypes that were actually generated. A threshold alone
-- cannot predict them: large warehouses also exist without the alternate trashdump artwork.
local Shapes = {}
local by_name, families

local function build()
    by_name, families = {}, {}
    local selector = prototypes.item[MergingChests.merge_selection_tool_name]
    for _, proto in ipairs(selector.get_entity_filters(defines.selection_mode.alt_select) or {}) do
        local base, w, h = MergingChests.get_merged_chest_info(proto.name)
        if base and w * h > 1 and prototypes.entity[base] then
            local family = families[base]
            if not family then
                family = {sizes = {}, ordered = {}}
                families[base] = family
            end
            local shape = {base = base, name = proto.name, w = w, h = h, area = w * h}
            by_name[proto.name] = shape
            local sizes = family.sizes
            sizes[w] = sizes[w] or {}
            if not sizes[w][h] or proto.name == MergingChests.get_merged_chest_name(base, w, h) then
                sizes[w][h] = shape
            end
        end
    end
    for _, family in pairs(families) do
        local ordered = family.ordered
        for _, column in pairs(family.sizes) do
            for _, shape in pairs(column) do ordered[#ordered + 1] = shape end
        end
        table.sort(ordered, function(a, b)
            if a.area ~= b.area then return a.area > b.area end
            return a.w > b.w
        end)
    end
end

function Shapes.get(name)
    if not by_name then build() end
    return by_name[name]
end

function Shapes.family(name)
    if not families then build() end
    return families[name]
end

function Shapes.transpose(shape)
    if shape.w == shape.h then return shape end
    local column = families[shape.base].sizes[shape.h]
    return column and column[shape.w]
end

-- Cache only dimensions encountered in this selection. A player can select a much
-- larger rectangle than the maximum legal size in either direction.
function Shapes.choose(family)
    local seen = {}
    return function(w, h)
        local column = family.sizes[w]
        if column and column[h] then return column[h], true end
        local row = seen[w]
        if not row then row = {}; seen[w] = row end
        if row[h] == nil then
            row[h] = false
            for _, shape in ipairs(family.ordered) do
                if shape.w <= w and shape.h <= h then
                    row[h] = shape
                    break
                end
            end
        end
        return row[h], false
    end
end

return Shapes
