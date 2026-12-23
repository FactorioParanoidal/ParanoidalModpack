if not settings.startup['bobmods-power-poles'].value then return end
local poles = require('prototypes.pole-series')
local result = {}
for _, row in ipairs(poles) do
  local base = data.raw['electric-pole'][row.base]
  if row.base ~= 'medium-electric-pole' then base.fast_replaceable_group = 'electric-pole' end
  for i, rating in ipairs(row.levels) do
    local entity = table.deepcopy(base)
    entity.name = poles.name(row, i + 1)
    entity.max_health, entity.maximum_wire_distance, entity.supply_area_distance = rating[1], rating[2], rating[3]
    -- Keep the donor's mining time, effects and sound, but not another
    -- owner's results, explicit placement item or link back to a lower tier.
    entity.minable = entity.minable or {mining_time = 0.5}
    entity.minable.results, entity.minable.result, entity.minable.count = nil, entity.name, nil
    if entity.placeable_by then entity.placeable_by = {item = entity.name, count = 1} end
    entity.next_upgrade = nil
    result[#result + 1] = entity
  end
end
data:extend(result)
