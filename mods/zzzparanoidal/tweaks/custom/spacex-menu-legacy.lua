-- SpaceX Get a Room (Ober3550): https://mods.factorio.com/mod/SpaceXGAR
-- Initial placement only: run before zzz's recipe/product sorting and compaction.
-- RCU is registered later.
for _, row in ipairs{
    {"a", "rocket-fuel low-density-structure rocket-control-unit satellite"},
    {"b", "rocket-silo"},
} do
    for name in row[2]:gmatch("%S+") do
        local item = data.raw.item[name]
        if item then item.subgroup = "space-exploration-" .. row[1] end
    end
end

if mods["space-age"] or mods["paranoidal-space-age-filter"] then
    local reactor = data.raw.item["fusion-reactor"]
    if reactor then reactor.subgroup = "space-exploration-y" end
end
