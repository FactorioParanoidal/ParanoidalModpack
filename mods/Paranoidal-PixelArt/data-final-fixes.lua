local request = data.raw["mod-data"]["ppa-pixel-requests"].data
if not (request.signals or request.items) then return end
local sprites = require("sprites")

-- Read final icon definitions, not dark-background variants. Keep the
-- published maps complete even in a mod set with only implicit recipes.
local function collect(kind, types, inherit)
    local paths = {}
    for type_name in pairs(types) do
        for name, prototype in pairs(data.raw[type_name] or {}) do
            if not prototype.hidden then
                local sprite = sprites.register(kind, prototype)
                if not sprite and inherit then sprite = inherit(prototype) end
                paths[name] = sprite
            end
        end
    end
    if next(paths) then
        data:extend {{type = "mod-data", name = "ppa-pixel-" .. kind, data = paths}}
    end
    return paths
end

local items = collect("item", defines.prototypes.item)
collect("quality", {quality = true})
if request.signals then
    local fluids = collect("fluid", {fluid = true})
    collect("virtual-signal", {["virtual-signal"] = true})
    collect("entity", defines.prototypes.entity)
    collect("space-location", defines.prototypes["space-location"])
    collect("asteroid-chunk", {["asteroid-chunk"] = true})
    -- No extra sprite for a recipe inheriting the main or sole product.
    collect("recipe", {recipe = true}, function(recipe)
        local results, main = recipe.results, recipe.main_product
        if recipe.icons or recipe.icon or not results or main == "" or (not main and #results ~= 1) then return end
        for _, result in ipairs(results) do
            if not main or main == result.name then
                return (result.type == "fluid" and fluids or items)[result.name]
            end
        end
    end)
end
sprites.finish()
