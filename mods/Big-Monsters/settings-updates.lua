-- Leave saved numbers intact. Only bool settings support forced_value.
if not mods['space-age'] then
  for _, event in ipairs({'gleba-invaders', 'demolisher'}) do
    data.raw['double-setting']['bm-' .. event .. '-min_evo'].hidden = true
    data.raw['int-setting']['bm-' .. event .. '-chance'].hidden = true
  end
  local planets = data.raw['bool-setting']['bm-spawn_on_sa_planets']
  planets.hidden, planets.forced_value = true, false
end
