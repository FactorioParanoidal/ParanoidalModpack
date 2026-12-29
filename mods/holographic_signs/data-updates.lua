local pixel_art = data.raw['mod-data'] and data.raw['mod-data']['ppa-pixel-requests']
if pixel_art then pixel_art.data.signals = true end

local lamp, sign = data.raw.technology.lamp, data.raw.recipe.hs_holo_sign
if lamp and sign then
    sign.enabled = false
    for _, effect in ipairs(lamp.effects or {}) do
        if effect.type == "unlock-recipe" and effect.recipe == sign.name then return end
    end
    local effects = {}
    for i, effect in ipairs(lamp.effects or {}) do effects[i] = effect end
    effects[#effects + 1] = {type = "unlock-recipe", recipe = sign.name}
    lamp.effects = effects
end
