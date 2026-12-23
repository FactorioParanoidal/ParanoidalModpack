-- После замены щебня кирпичом в bi-bio-farm, но до поздней переработки.
-- Имена рецептов Bio Industries сохраняются для настроенных машин.
local raw = data.raw
local aliases = require("tweaks.recipe.item-aliases")
local crushed = {["stone-crushed"] = "angels-stone-crushed"}
local legacy = raw.item["stone-crushed"]
if raw.item["angels-stone-crushed"] then
    local ok, conflict = aliases.recipes(raw.recipe, crushed)
    if ok then
        aliases.triggers(raw.technology, crushed)
        if legacy then legacy.hidden, legacy.hidden_in_factoriopedia = true, true end
    else
        log("zzzparanoidal: retaining crushed stone for " .. conflict)
    end
end

-- BI uses the former Angel ID in its crusher even when that item no longer
-- exists. AAI's separate `sand` is still needed until the late sand merge.
local sand = raw.item["angels-solid-sand"]
local recipe = raw.recipe["bi-sand"]
if sand and recipe then
    aliases.recipes({[recipe.name] = recipe}, {["solid-sand"] = sand.name})
end

-- AAI is optional. Its absence must not prevent the material substitution.
if not mods["aai-industry"] then return end
local function sand_icon(prototype)
    if not prototype then return end
    prototype.icon = "__aai-industry__/graphics/icons/sand.png"
    prototype.icon_size, prototype.icons = 64, nil
end
sand_icon(sand)
sand_icon(recipe) -- main_product = "": needs an explicit icon
sand_icon(raw.recipe["sand-sluicing"])
