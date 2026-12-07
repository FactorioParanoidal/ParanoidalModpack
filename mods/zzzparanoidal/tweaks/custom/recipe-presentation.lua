-- Explicit exceptions approved from the crafting-menu screenshots.
-- Run after menu artwork, before recipe -> item sync. Keep process overlays.
local function match_product(recipe_name, item_name, keep_overlays, match_name)
    local recipe = data.raw.recipe[recipe_name]
    local item = data.raw.item[item_name]
    if not recipe or not item then return end

    local layers
    if item.icons then
        layers = table.deepcopy(item.icons)
    elseif item.icon then
        layers = {{icon = item.icon, icon_size = item.icon_size or 64}}
    else
        return
    end
    -- These explicit recipes use layer 1 for the product; the rest identify the process.
    if keep_overlays then
        for i = 2, #(recipe.icons or {}) do
            layers[#layers + 1] = table.deepcopy(recipe.icons[i])
        end
    end
    recipe.icons = layers
    recipe.icon = nil
    recipe.icon_size = nil
    recipe.icon_mipmaps = nil
    if match_name then
        recipe.localised_name = table.deepcopy(item.localised_name or {"item-name." .. item_name})
    end
end

-- Plain rubber uses the perforated tile in the inventory and in both production paths.
for _, name in ipairs({"bob-rubber", "angels-solid-rubber"}) do
    local rubber = data.raw.item[name]
    if rubber then
        rubber.icon = "__zzzparanoidal__/graphics/reskins-library/rubber.png"
        rubber.icon_size = 64
        rubber.icons, rubber.icon_mipmaps = nil, nil
    end
end
match_product("bob-rubber", "bob-rubber", true)

local raw_brick = data.raw.item["angels-clay-brick-raw"]
if raw_brick then
    raw_brick.icon = "__zzzparanoidal__/graphics/recipe-presentation/clay-brick-raw.png"
    raw_brick.icon_size = 64
    raw_brick.icons = nil
    raw_brick.icon_mipmaps = nil
end
match_product("angels-clay-brick-raw", "angels-clay-brick-raw")
-- For the turret the approved crafting-menu artwork is authoritative, not the old item.
local turret = data.raw.item["bi-dart-turret"]
if turret then
    turret.icon = "__zzzparanoidal__/graphics/Bio_Industries_graphics/graphics/icons/entity/dart_turret.png"
    turret.icon_size = 64
    turret.icons = nil
    turret.icon_mipmaps = nil
end
-- The placed turret shows the same artwork (alerts, planners, building pickers).
local turret_entity = data.raw["ammo-turret"]["bi-dart-turret"]
if turret and turret_entity then
    turret_entity.icon = turret.icon
    turret_entity.icon_size = turret.icon_size
    turret_entity.icons = nil
    turret_entity.icon_mipmaps = nil
end
match_product("bi-dart-turret", "bi-dart-turret")

for _, name in ipairs({"quartz-glass", "glass-from-ore4", "angels-plate-glass",
    "angels-plate-glass-2", "angels-plate-glass-3"}) do
    match_product(name, "bob-glass", true)
end
for _, name in ipairs({"bob-titanium-electrolysis-x", "angels-plate-titanium", "angels-plate-titanium-2"}) do
    match_product(name, "bob-titanium-plate", true, true)
end
for _, name in ipairs({"angels-steel-gear-wheel-casting", "ASE-steel-gear-casting-expendable",
    "ASE-steel-gear-casting-advanced"}) do
    match_product(name, "bob-steel-gear-wheel", true)
    local recipe = data.raw.recipe[name]
    if recipe then recipe.localised_name = {"recipe-name." .. name} end
end

-- Batch 2: item icon is authoritative for recipes (recipe overlays are kept).
-- Angels crushed stone: user-approved (2026-10-11) Bio Industries rubble pile replaces
-- the grey Angels artwork on the item; recipes below inherit it from the item.
do
    local item = data.raw.item["angels-stone-crushed"]
    if item then
        item.icon = "__Bio_Industries_2__/graphics/icons/crushed-stone.png"
        item.icon_size = 64
        item.icons, item.icon_mipmaps = nil, nil
        item.pictures = nil -- Use the same artwork on belts instead of Angels' variants.
    end
    local recipe = data.raw.recipe["angels-stone-crushed"]
    if item and recipe and item.icon then
        recipe.icons = {{icon = item.icon, icon_size = item.icon_size or 64}}
        recipe.icon, recipe.icon_size, recipe.icon_mipmaps = nil, nil, nil
    end
end

-- Crushed stone grinding (bi-sand, Angels ore crushers): sand base plus a small crushed-stone mark.
-- The name replaces the Bio Industries texts, which name the removed stone crusher.
do
    local sand = data.raw.item["angels-solid-sand"]
    local crushed = data.raw.item["angels-stone-crushed"]
    local recipe = data.raw.recipe["bi-sand"]
    if recipe then
        recipe.localised_name = {"recipe-name.paranoidal-bi-sand"}
        recipe.localised_description = {"recipe-description.paranoidal-bi-sand"}
        if sand and sand.icon and crushed and crushed.icon then
            local crushed_size = crushed.icon_size or 64
            recipe.icons = {
                {icon = sand.icon, icon_size = sand.icon_size or 64},
                {icon = crushed.icon, icon_size = crushed_size, scale = 14 / crushed_size, shift = {-10, -10}},
            }
            recipe.icon, recipe.icon_size, recipe.icon_mipmaps = nil, nil, nil
        end
    end
end

-- Brass gear casting and tungsten roll casting: item artwork as base, melt/mold/I-II marks kept.
for _, name in ipairs({"angels-brass-gear-wheel-casting", "ASE-brass-gear-casting-expendable",
    "ASE-brass-gear-casting-advanced"}) do
    match_product(name, "bob-brass-gear-wheel", true)
end
for _, name in ipairs({"angels-roll-tungsten-casting", "angels-roll-tungsten-casting-fast"}) do
    match_product(name, "angels-roll-tungsten", true)
end

-- Sodium chloride: white lumps as base of the recipe whose main product is the salt.
do
    local lumps = data.raw.recipe["angels-solid-salt-from-saline"]
    lumps = lumps and lumps.icons and lumps.icons[1]
    local recipe = data.raw.recipe["angels-solid-sodium-hypochlorite-decomposition"]
    if lumps and recipe and recipe.icons and recipe.icons[2] then
        recipe.icons[1] = table.deepcopy(lumps)
    end
end

-- Wooden board: one substrate, with source marks clear of the bottom-right quantity.
do
    local board = data.raw.item["bob-wooden-board"]
    if board then
        board.icon = "__zzzparanoidal__/graphics/atlas-icons/zzzparanoidal/recipe-presentation/wooden-board-128.png"
        board.icon_size = 128
        board.icons, board.icon_mipmaps = nil, nil
        match_product("wooden-board-paper", "bob-wooden-board")
        for recipe_name, source_name in pairs({
            ["bob-wooden-board"] = "wood",
            ["bi-press-wood"] = "bi-woodpulp",
            ["wooden-board-paper"] = "angels-solid-paper",
        }) do
            local recipe, source = data.raw.recipe[recipe_name], data.raw.item[source_name]
            if recipe and source and (source.icons or source.icon) then
                match_product(recipe_name, "bob-wooden-board")
                local marks = source.icons and table.deepcopy(source.icons)
                    or {{icon = source.icon, icon_size = source.icon_size or 64}}
                for _, layer in ipairs(marks) do
                    layer.icon_size = layer.icon_size or source.icon_size or 64
                    layer.scale = 14 / layer.icon_size
                    layer.shift = {9, -9}
                    recipe.icons[#recipe.icons + 1] = layer
                end
            end
        end
    end
end
