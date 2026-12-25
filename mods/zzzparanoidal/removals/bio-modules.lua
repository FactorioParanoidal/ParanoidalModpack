-- Решение 2021 года, 897a7572cc: исключить агромодули, включая варианты Bob.
-- Категория остаётся: на неё ссылаются ограничения машин и совместимость.
local raw, removed, unlocks = data.raw, {}, {}
local any = false
for i = 1, 8 do
  local name = i == 1 and "angels-bio-yield-module" or "angels-bio-yield-module-" .. i
  local reverse = name .. "-recycling"
  if raw.module[name] or raw.recipe[name] or raw.recipe[reverse] or raw.technology[name] then any = true end
  removed[name], unlocks[name], unlocks[reverse] = true, true, true
  raw.module[name], raw.recipe[name], raw.recipe[reverse], raw.technology[name] = nil, nil, nil, nil
end
if not any then return end

-- Не изменяем на месте общие массивы, в том числе у копий чужих технологий.
local function retained(rows, effects)
  local kept
  for i, row in ipairs(rows) do
    local drop = effects and row.type == "unlock-recipe" and unlocks[row.recipe] or not effects and removed[row]
    if drop then
      if not kept then
        kept = {}
        for j = 1, i - 1 do kept[j] = rows[j] end
      end
    elseif kept then kept[#kept + 1] = row end
  end
  return kept or rows
end
for _, tech in pairs(raw.technology) do
  if tech.prerequisites then tech.prerequisites = retained(tech.prerequisites, false) end
  if tech.effects then tech.effects = retained(tech.effects, true) end
end
