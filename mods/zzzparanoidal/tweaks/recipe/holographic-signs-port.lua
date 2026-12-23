-- 1.1 source: zzzparanoidal/prototypes/micro-final-fix.lua (AKMF block).

if not mods["holographic_signs"] then return end

require("__zzzparanoidal__.paralib")

local sign = data.raw.recipe.hs_holo_sign
if not sign then return end

-- Штатный ранний источник — lamp. В ветках без этого открытия
-- сохраняем порт из 1.1, но не запираем рецепт отсутствующей технологией.
for _, name in ipairs({"lamp", "circuit-network"}) do
    local tech = data.raw.technology[name]
    for _, effect in ipairs(tech and tech.effects or {}) do
        if effect.type == "unlock-recipe" and effect.recipe == sign.name then
            sign.enabled = false
            return
        end
    end
end
if data.raw.technology["circuit-network"] then
    paralib.bobmods.lib.tech.add_recipe_unlock("circuit-network", sign.name)
    sign.enabled = false
end
