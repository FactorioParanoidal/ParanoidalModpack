local Settings = {}

Settings.PollutionLayer = "visible-pollutants-layer"
Settings.PollutionOpacity = "visible-pollutants-opacity"
Settings.PollutionSeeThroughMaxOpacity = "visible-pollutants-see-through-max-opacity"
Settings.MinConsideredPollution = "visible-pollutants-min"
Settings.MaxConsideredPollution = "visible-pollutants-max"
Settings.PollutionRangeExponent = "visible-pollutants-exponent"
Settings.BlendInAmount = "visible-pollutants-blend-in"
Settings.MaxLifetimeMinutes = "visible-pollutants-ttl-minutes"
Settings.MaxSpriteUpdatesPerTick = "visible-pollutants-update-limit"
Settings.EdgeSmog = "visible-pollutants-edge-smog"
Settings.UpdateChartColors = "visible-pollutants-update-chart-colors"
Settings.AddToPlanets = "visible-pollutants-add-to-planets"
Settings.EnableSolarOcclusion = "visible-pollutants-enable-solar-occlusion"
Settings.SolarEfficiencyReduction = "visible-pollutants-solar-occlusion-reduction"
Settings.MaxSolarUpdatesPerTick = "visible-pollutants-solar-occlusion-update-limit"

function Settings.update_caches()
  Sprite.RenderLayer = settings.global[Settings.PollutionLayer].value
  Sprite.Opacity = settings.global[Settings.PollutionOpacity].value
  Sprite.MaxImportantOpacity = settings.global[Settings.PollutionSeeThroughMaxOpacity].value
  Sprite.MaxNearbyOpacity = math.pow(Sprite.MaxImportantOpacity, 0.6)
  local low = settings.global[Settings.MinConsideredPollution].value
  local high = settings.global[Settings.MaxConsideredPollution].value
  Pollution.MinPollutionShown = low
  Pollution.MaxPollutionShown = math.max(high, low + 1)
  Pollution.ConfiguredMaxPollution = high <= low and high or nil
  Pollution.Exponent = settings.global[Settings.PollutionRangeExponent].value
  Sprite.BlendIn = settings.global[Settings.BlendInAmount].value
  Sprite.OutOfBoundsSpriteTTL = settings.global[Settings.MaxLifetimeMinutes].value * 60 * 60
  Sprite.MaxUpdatesPerTick = settings.global[Settings.MaxSpriteUpdatesPerTick].value
  Solar.OcclusionEnabled = settings.global[Settings.EnableSolarOcclusion].value
  Solar.MaxEfficiencyReduction = settings.global[Settings.SolarEfficiencyReduction].value
  Solar.MaxUpdatesPerTick = settings.global[Settings.MaxSolarUpdatesPerTick].value
end

local function chart_style(surface)
  local p = surface.pollutant_type
  if not p then return false end
  local c = p.chart_color
  return { p.name, c.r or c[1] or 0, c.g or c[2] or 0, c.b or c[3] or 0, c.a or c[4] or 1 }
end

local function same_style(a, b)
  if a == b then return true end -- covers two pollutant-free surfaces
  if not a or not b then return false end
  for i = 1, 5 do if a[i] ~= b[i] then return false end end
  return true
end

-- VP owns pollutant chart colours, not the rest of the map. Compare effective prototypes
-- (including later mods' changes) and surface assignments, not just our startup checkbox.
function Settings.refresh_chart(full)
  local previous, current = storage.vp_chart_state, {}
  full = full or not previous
  for _, surface in pairs(game.surfaces) do -- LuaCustomTable iterates by name, not index
    local index = surface.index
    local style = chart_style(surface)
    current[index] = style
    if not full and not same_style(previous[index], style) then
      for _, force in pairs(game.forces) do force.rechart(surface) end
    end
  end
  if full then for _, force in pairs(game.forces) do force.rechart() end end
  storage.vp_chart_state = current
end

return Settings
