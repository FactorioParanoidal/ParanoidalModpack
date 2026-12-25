-- Only the Industries rows still used by Paranoidal's later menu passes.
-- An optional Industries install still provides its own groups.
if not mods["angelsindustries"] then
    local function add_group(name, order, icon, size)
        data:extend({{
            type = "item-group", name = name, order = "la[angels]-e[industries]-" .. order,
            icons = {
                { icon = icon, icon_size = size, scale = 64 / size },
                { icon = "__angelsrefininggraphics__/graphics/icons/void.png", icon_size = 32,
                    scale = 64 / 32 * 0.35, shift = { 20, -20 } },
            },
        }})
    end
    add_group("angels-components", "aa", "__base__/graphics/item-group/intermediate-products.png", 128)
    add_group("angels-power", "c", "__base__/graphics/technology/steam-power.png", 256)
    add_group("angels-vehicles", "e", "__base__/graphics/technology/automobilism.png", 256)
    data:extend({
        { type = "item-subgroup", name = "angels-basic-intermediate", group = "angels-components", order = "a[basic]-a" },
        { type = "item-subgroup", name = "angels-board", group = "angels-components", order = "b[electronics]-a[basic-board]" },
        { type = "item-subgroup", name = "angels-loaded-circuit-board", group = "angels-components", order = "b[electronics]-c[loaded-circuit-board]" },
        { type = "item-subgroup", name = "angels-power-poles", group = "angels-power", order = "e[power-poles]-a" },
        { type = "item-subgroup", name = "angels-vehicle-equipment-bobrobot-d", group = "angels-vehicles", order = "dc-b[robot]-d[roboport]" },
    })
    if mods["bobpower"] and settings.startup["bobmods-power-poles"].value then
        data:extend({
            { type = "item-subgroup", name = "angels-medium-power-poles", group = "angels-power", order = "e[power-poles]-b[medium]" },
            { type = "item-subgroup", name = "angels-big-power-poles", group = "angels-power", order = "e[power-poles]-c[big]" },
            { type = "item-subgroup", name = "angels-sub-power-poles", group = "angels-power", order = "e[power-poles]-d[substation]" },
        })
    end
end

data:extend({
    { type = "item-subgroup", name = "transport-rail", group = "angels-vehicles", order = "a" },
    { type = "item-subgroup", name = "transport-rail-other", group = "angels-vehicles", order = "b" },
})
