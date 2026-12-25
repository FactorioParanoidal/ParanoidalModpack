local sites = require('sites')
local catalog = {}

local function available(variant)
    if variant == sites.main then return true end
    if variant == sites.helion then return false end -- supplied later by Nuclear
    local setting = settings.startup[variant.setting]
    if not (mods['space-exploration'] and setting and setting.value) then return false end
    local raw, name = data.raw, variant.final
    if not (raw[variant.class] and raw[variant.class][name] and raw.item[name]
        and raw.recipe[name] and raw.recipe[name].ingredients and raw.technology[variant.technology]) then
        return false
    end
    if variant == sites.probe then
        for _, item in ipairs({'se-heat-shielding', 'se-holmium-cable', 'se-heavy-girder', 'se-aeroframe-scaffold', 'se-aeroframe-pole'}) do
            if not raw.item[item] then return false end
        end
    end
    return true
end

for _, variant in ipairs(sites.all) do
    if available(variant) then catalog[#catalog + 1] = variant end
end

function catalog.icons(variant)
    return {{icon = '__Rocket-Silo-Construction__/graphics/icon/' .. variant.icon .. '.png', icon_size = 64}}
end

return catalog
