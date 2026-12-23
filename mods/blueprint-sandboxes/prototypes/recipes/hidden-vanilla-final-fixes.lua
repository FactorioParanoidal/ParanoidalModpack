local function place(name, group, order)
    local item = data.raw.item[name]
    if not (item and data.raw.recipe[BPSB.pfx .. name]) then return end
    item.subgroup, item.order = BPSB.pfx .. group, order
end

for i, name in ipairs({"loader", "fast-loader", "express-loader", "turbo-loader"}) do
    place(name, "loaders", "a-" .. string.char(96 + i))
end

-- Infinity filters remain usable by everyone. Other mods may have removed
-- one of the helper items or entities between updates and final fixes.
for i, name in ipairs({"electric-energy-interface", "heat-interface", "infinity-chest", "infinity-pipe", "infinity-cargo-wagon"}) do
    place(name, "infinity", "a-" .. string.char(96 + i))
    local kind = name == "infinity-chest" and "infinity-container" or name
    local entity = data.raw[kind] and data.raw[kind][name]
    if entity then entity.gui_mode = "all" end
end
