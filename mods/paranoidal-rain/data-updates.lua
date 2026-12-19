-- The forecast needs a radar network: after bob-radar-2 (bobwarfare), otherwise after the radar technology.
local tech = data.raw.technology["prain-weather-forecast"]
if tech then
  local techs = data.raw.technology
  local radar = techs["bob-radar-2"] and "bob-radar-2" or techs.radar and "radar"
  if radar then
    local prerequisites = tech.prerequisites or {}
    for _, name in ipairs(prerequisites) do if name == radar then return end end
    prerequisites[#prerequisites + 1] = radar
    tech.prerequisites = prerequisites
  end
end
