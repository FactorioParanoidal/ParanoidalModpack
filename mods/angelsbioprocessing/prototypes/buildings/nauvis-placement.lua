-- Respect an existing explicit setting and leave implicit map generation
-- alone. Creating a partial allowlist here can suppress unrelated entities.
return function(...)
  local nauvis = data.raw.planet and data.raw.planet.nauvis
  local map = nauvis and nauvis.map_gen_settings
  local placement = map and map.autoplace_settings
  local settings = placement and placement.entity and placement.entity.settings
  if not settings then return end
  for _, name in ipairs({...}) do
    if settings[name] == nil then settings[name] = {} end
  end
end
