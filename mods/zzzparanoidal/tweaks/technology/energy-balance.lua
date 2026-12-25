require("__zzzparanoidal__.paralib")

-- Железоугольный аккумулятор идёт после основ электрификации AAI.
if data.raw.technology["fe-c-accumulator"] and data.raw.technology["electricity"] then
    paralib.bobmods.lib.tech.add_prerequisite("fe-c-accumulator", "electricity")
end

-- Один проход по открытиям. Не закрывать стартовый рецепт без его технологии.
local unlocks = require("tweaks.technology.unlock-batch")
local moves = {}
for _, pair in ipairs({{"condensator", "electricity"}, {"lighted-small-electric-pole", "lamp"}}) do
    local recipe = data.raw.recipe[pair[1]]
    if recipe and not recipe.hidden and unlocks.active(data.raw.technology[pair[2]]) then
        moves[#moves + 1] = {pair[1], {pair[2]}}
    end
end
unlocks.apply(moves, false)
for _, move in ipairs(moves) do paralib.bobmods.lib.recipe.enabled(move[1], false) end
