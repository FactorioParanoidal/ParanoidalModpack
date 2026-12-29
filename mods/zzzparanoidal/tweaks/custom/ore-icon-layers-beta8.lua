-- An ore must look the same everywhere: as on the ground/belt (Beta 8 bobicons pictures) and in the
-- inventory. Composite icons of recipes, technologies, etc. still carried older ore art: the 2.0
-- bobores/Reskins files and the Reskins 1.1 snapshots baked into the Beta 8 menu patches
-- (refining-smelting-menu-beta8). Run after all icon/menu patches and repoint such layers.
-- Only layers are swapped: placement, tint, shift and the visual size are kept; gameplay untouched.
local entries = require("tweaks.custom.bobicons-beta8-data")
local ore_pictures = require("tweaks.custom.bobicons-beta8-ore-pictures-data")

-- Most menu layers now use the same files as entry.before below. Tungsten's item
-- starts with the Smelting icon instead, so its Reskins menu file still needs a key.
local menu_snapshots = {
    ["__reskins-library__/graphics/icons/shared/ores/bob-tungsten-ore/bob-tungsten-ore.png"] = "tungsten-ore",
    ["__zzzparanoidal__/graphics/refining-smelting-menu-beta8/ba08c1386af301c822fc.png"] = "bob-tin-ore",
    ["__zzzparanoidal__/graphics/reskins-overrides/reskins-angels/icons/smelting/ores/tin-ore/tin-ore.png"] = "bob-tin-ore",
    ["__zzzparanoidal__/graphics/refining-smelting-menu-beta8/70ecddc333966186b528.png"] = "bob-silver-ore",
}

-- Target: the curated Beta 8 item icon of every ore that has Beta 8 ground pictures.
local targets, sources = {}, {}
for _, entry in ipairs(entries) do
    if entry.type == "item" and ore_pictures[entry.name] and entry.after.icon then
        targets[entry.name] = {icon = entry.after.icon, icon_size = entry.after.icon_size}
        local before = entry.before
        local old = before.icon and before or (before.icons and #before.icons == 1 and before.icons[1])
        if old then sources[old.icon] = entry.name end
        local short = entry.name:gsub("^bob%-", "")
        sources["__bobores__/graphics/icons/" .. short .. ".png"] = entry.name
    end
end
for file, name in pairs(menu_snapshots) do sources[file] = name end

-- Resolve only after the snapshot overrides, once per source rather than per layer.
for file, name in pairs(sources) do sources[file] = targets[name] end

local remapped = 0
for _, prototypes in pairs(data.raw) do
    for _, prototype in pairs(prototypes) do
        if type(prototype) == "table" then
            if type(prototype.icons) == "table" then
                for _, layer in ipairs(prototype.icons) do
                    local target = type(layer) == "table" and sources[layer.icon]
                    if target then
                        local old_size = layer.icon_size or 64
                        layer.icon = target.icon
                        layer.icon_size = target.icon_size
                        layer.icon_mipmaps = nil
                        -- Keep the visual size; an absent scale already means the same size for any icon_size.
                        if layer.scale then layer.scale = layer.scale * old_size / target.icon_size end
                        remapped = remapped + 1
                    end
                end
            else
                local target = sources[prototype.icon]
                if target then
                    prototype.icon = target.icon
                    prototype.icon_size = target.icon_size
                    prototype.icon_mipmaps = nil
                    remapped = remapped + 1
                end
            end
        end
    end
end
log("[ore-icon-layers-beta8] remapped=" .. remapped)
