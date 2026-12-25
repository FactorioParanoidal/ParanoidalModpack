---@diagnostic disable

local migration = {}

local function scale_boni(factory)
    -- Older live clones share this map. Each plan reads the original scale,
    -- including plans in another district or player table.
    local scaled = {}
    for recipe_name, bonus in pairs(factory.productivity_boni) do
        scaled[recipe_name] = math.floor(bonus * 100 + 1e-4)
    end
    factory.productivity_boni = scaled
end

function migration.player_table(player_table)
    for district in player_table.realm:iterator() do
        for factory in district:iterator() do scale_boni(factory) end
    end
end

migration.packed_factory = scale_boni

return migration
