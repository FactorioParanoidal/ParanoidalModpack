-- Each call returns editable entries. The cached catalogue depends only on
-- prototypes and is rebuilt on control reload, never written into a save.
local catalogue
local function quality_order(a, b)
    if a.level == b.level then return a.name < b.name end
    return a.level < b.level
end

function get_quality_names(max_level)
    if not script.active_mods.quality then return {} end
    if not catalogue then
        catalogue = {}
        for name, proto in pairs(prototypes.quality) do
            if proto.level > 0 and not proto.hidden then
                catalogue[#catalogue + 1] = {name = name, level = proto.level}
            end
        end
        table.sort(catalogue, quality_order)
    end
    local result = {}
    max_level = max_level or 100
    for i = 1, #catalogue do
        local q = catalogue[i]
        if q.level > max_level then break end
        result[i] = {name = q.name, level = q.level}
    end
    return result
end
