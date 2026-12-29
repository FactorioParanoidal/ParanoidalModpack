-- Crafting-menu icons are authoritative. Never choose between different recipe icons.
local M = {}

-- Recipes of these item groups never give their icon to an item (Yuoki exchange/transmutation
-- recipes would otherwise make ores, plates and fuels conflict or wear the exchange icon).
local foreign_icon_groups = {
    yuoki = true, ["yuoki-energy"] = true, ["yuoki-atomics"] = true, yuoki_liquids = true,
    j_yuoki_logistics = true, yi_engines = true, yie_harvest = true,
}

-- These recipes depict inputs/processes, not the product (wood/fibre marks,
-- crystallization liquid or sorting). Keep the item's own curated artwork.
local product_icon_authoritative = {
    concrete = true, -- The recipe tier mark is not part of the item artwork.
    ["angels-solid-manganese-oxide"] = true,
    ["angels-solid-fertilizer"] = true,
    ["uranium-fuel-cell"] = true,
    ["ye_dna_fish2"] = true,
    ["ASE-sand-die"] = true,
    ["bob-wooden-board"] = true,
    ["bob-fibreglass-board"] = true,
    ["bob-thorium-ore"] = true,
    ["bob-amethyst-ore"] = true,
    ["bob-diamond-ore"] = true,
    ["bob-emerald-ore"] = true,
    ["bob-ruby-ore"] = true,
    ["bob-sapphire-ore"] = true,
    ["bob-topaz-ore"] = true,
}

-- These Beta 8 recipes now share their PNG with the product. Keep installing
-- the single recipe layer (and clearing legacy mipmaps) even when paths match.
local layered_products = {
    ["heavy-armor-2"] = true,
    ["w93-hardened-inserter"] = true, ["w93-slowdown-magazine"] = true,
    ["w93-radar-turret"] = true, ["w93-scattergun-turret"] = true,
    ["w93-modular-gun-hmg"] = true, ["w93-modular-gun-beam"] = true,
    ["w93-modular-gun-hcannon"] = true, ["w93-modular-gun-lcannon"] = true,
    ["w93-modular-gun-plaser"] = true, ["w93-modular-gun-rocket"] = true,
    ["w93-modular-gun-radar"] = true, ["w93-modular-gun-radar2"] = true,
}

local function equal(a, b, layer)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    if layer and (a.icon_size or 64) ~= (b.icon_size or 64) then return false end
    for k, v in pairs(a) do
        if not (layer and k == "icon_size") and not equal(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if not (layer and k == "icon_size") and a[k] == nil then return false end
    end
    return true
end

-- Input layers are borrowed until a winner is installed. A missing size
-- compares exactly like an explicit 64 without touching either owner.
local function icon_layers(prototype)
    if prototype.icons then
        return prototype.icons
    elseif prototype.icon then
        return {{icon = prototype.icon, icon_size = prototype.icon_size or 64}}
    end
end

local function same_icons(a, b)
    if a == b then return true end
    if not a or not b or #a ~= #b then return false end
    for key, value in pairs(a) do
        if not equal(value, b[key], type(key) == "number") then return false end
    end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

local function by_recipe(a, b) return a.name < b.name end

function M.apply(raw, item_types, emit)
    local items, candidates, blocked = {}, {}, {}
    local report = {changed = {}, conflicts = {}, ambiguous = {}}
    for item_type in pairs(item_types) do
        for name, item in pairs(raw[item_type] or {}) do items[name] = item end
    end

    -- Collect before writing: recipe fallback must not depend on traversal order.
    local subgroups = raw["item-subgroup"] or {}
    local function foreign(subgroup_name)
        local subgroup = subgroup_name and subgroups[subgroup_name]
        return subgroup and foreign_icon_groups[subgroup.group] or false
    end
    -- A foreign-group recipe still speaks for items of its own groups.
    local function ignored(recipe, item_name)
        local item = items[item_name]
        return foreign(recipe.subgroup) and not (item and foreign(item.subgroup))
    end
    for name, recipe in pairs(raw.recipe or {}) do
        if not recipe.hidden then
            local results = recipe.results or {}
            local product = #results == 1 and results[1] or nil
            if product and (product.type or "item") == "item" and items[product.name]
                and not ignored(recipe, product.name) then
                local layers = icon_layers(recipe)
                if layers then
                    local list = candidates[product.name] or {}
                    candidates[product.name] = list
                    list[#list + 1] = {name = name, layers = layers}
                end
            elseif #results > 1 then
                report.ambiguous[#report.ambiguous + 1] = name
                for _, result in ipairs(results) do
                    if (result.type or "item") == "item" and not ignored(recipe, result.name) then
                        blocked[result.name] = true
                    end
                end
            end
        end
    end

    local names = {}
    for name in pairs(candidates) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local list = candidates[name]
        if #list > 1 then table.sort(list, by_recipe) end
        local conflict = product_icon_authoritative[name] and "process-icon"
            or (blocked[name] and "multiple-products" or nil)
        if not product_icon_authoritative[name] then
            for i = 2, #list do
                if not same_icons(list[i].layers, list[1].layers) then
                    conflict = "different-icons"
                    break
                end
            end
        end
        if conflict then
            local recipes = {}
            for _, candidate in ipairs(list) do recipes[#recipes + 1] = candidate.name end
            local entry = name .. " [" .. conflict .. "]: " .. table.concat(recipes, ", ")
            report.conflicts[#report.conflicts + 1] = entry
            emit("[recipe-item-icon-sync] skipped " .. entry)
        elseif not same_icons(icon_layers(items[name]), list[1].layers)
            or (layered_products[name] and list[1].name == name and items[name].icon and not items[name].icons) then
            local item = items[name]
            item.icons = table.deepcopy(list[1].layers)
            for _, layer in ipairs(item.icons) do layer.icon_size = layer.icon_size or 64 end
            item.icon = nil
            item.icon_size = nil
            item.icon_mipmaps = nil
            -- Alt-mode artwork is a separate, intentionally higher-contrast icon.
            report.changed[#report.changed + 1] = name
            emit("[recipe-item-icon-sync] changed " .. name .. " <- " .. list[1].name)
        end
    end
    table.sort(report.ambiguous)
    for _, name in ipairs(report.ambiguous) do
        emit("[recipe-item-icon-sync] multiple-products " .. name)
    end
    emit(string.format("[recipe-item-icon-sync] changed=%d conflicts=%d multiple-products=%d",
        #report.changed, #report.conflicts, #report.ambiguous))
    return report
end

return M
