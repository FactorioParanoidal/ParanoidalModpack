-- Processing and research share the Bob menu order. Neither the order of
-- mining rolls nor the Angel crystallization indices belong to this series.
local stones = { "ruby", "sapphire", "emerald", "amethyst", "topaz", "diamond" }
local function series(make, grade)
  local rows = {}
  for level = grade or 3, grade or 5 do
    for index, gem in ipairs(stones) do
      rows[#rows + 1] = make("bob-" .. gem .. "-" .. level, level, gem, index)
    end
  end
  return rows
end

local function unlock(name) return { type = "unlock-recipe", recipe = name } end
local function unlocks(grade) return series(unlock, grade) end
return { series = series, unlocks = unlocks }
