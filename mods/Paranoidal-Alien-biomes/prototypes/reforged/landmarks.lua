-- Climate edges on Nauvis. Register only where both the terrain and artwork exist.
-- No additional noise layers: the engine already has temperature, moisture and elevation.
local terrain = require("prototypes/reforged/geography").tiles
local economy = settings.startup["alien-biomes-reforged-atlas"].value == "economy"
local vegetation = settings.startup["alien-biomes-disable-vegetation"].value ~= "Enabled"
local decor = data.raw["optimized-decorative"]
local nauvis = data.raw.planet.nauvis
local groups = nauvis and nauvis.map_gen_settings and nauvis.map_gen_settings.autoplace_settings
local enabled = groups and groups.decorative and groups.decorative.settings
local additions = {}

local function first(prefix, axes)
  for colour in pairs(axes) do
    local id = prefix .. colour
    if decor[id] then return id end
  end
end

-- The templates are the actual post-economy sprites, not paths into the full atlas.
-- Each part: source, scale, horizontal / vertical displacement in tiles, tint.
-- Keep each sprite inside the two-tile margin reserved by RSO around resources.
local function site(id, tiles, probability, parts)
  if not (tiles and tiles[1]) then return end
  local count = economy and 2 or 4
  local pictures = {}
  for i = 1, count do pictures[i] = {layers={}} end
  for layer = 1, economy and 2 or #parts do
    local part = parts[layer]
    local source = decor[part[1]]
    if not (source and source.pictures and source.pictures[1]) then return end
    for i, picture in ipairs(pictures) do
      local frame = source.pictures[1 + ((i - 1 + (part.offset or 0)) % #source.pictures)]
      if part.mask then frame = frame.layers and frame.layers[part.mask] end
      if not (frame and frame.filename) then return end
      local sprite = table.deepcopy(frame)
      sprite.scale = part[2]
      sprite.shift = {i % 2 == 0 and -part[3] or part[3], part[4]}
      if part[5] then sprite.tint = part[5] end
      -- One small emissive accent in selected compositions, never a light entity.
      if part.glow and not economy and i % 2 == 1 then
        sprite.draw_as_glow = true
        sprite.blend_mode = "additive"
      end
      picture.layers[layer] = sprite
    end
  end
  local name = "pab-" .. id
  additions[#additions + 1] = {
    type="optimized-decorative", name=name, localised_name={"pab-landmark." .. id},
    subgroup="grass", order="b[decorative]-m[landmarks]-" .. id, render_layer="decorative",
    collision_box={{-0.9,-0.65},{0.9,0.65}},
    collision_mask={layers={doodad=true,water_tile=true}, not_colliding_with_itself=true},
    -- Compete with the existing medium scree rather than stacking a second scatter pass.
    autoplace={order="a[doodad]-a[rock]-c[medium]", tile_restriction=table.deepcopy(tiles),
               probability_expression=probability},
    pictures=pictures,
  }
  if enabled then enabled[name] = {} end
end

local minerals = alien_biomes.spec.mineral.axes
local shard = first("sand-small-rock-", minerals)
  or (decor["small-rock-white"] and "small-rock-white" or "small-rock-volcanic")
local crust = first("sand-dune-decal-", minerals)
local lava = first("lava-decal-", alien_biomes.spec.volcanic.axes)

if vegetation then
  site("tundra", terrain.snow, "0.013 * (temperature > -12) * (moisture > 0.62)", {
    {"cane-cluster", 0.37, 0.18,-0.25, {0.72,0.89,0.98}},
    {"hairy-grass-turquoise", 0.56,-0.12,0.05, {0.60,0.69,0.42}},
    {"hairy-grass-turquoise", 0.33, 0.40,0.18, {0.76,0.75,0.55}, offset=4},
  })
  -- Include the wet edge of inland sand (moisture up to 0.4), not just beaches.
  site("oasis", terrain.sand, "0.012 * (moisture > 0.34) * (temperature > 15) * (elevation < 12)", {
    {"puddle-decal", 0.34, 0,0, {0.7,1,1}},
    {"pita-green", 0.55,-0.56,-0.18, {0.42,0.80,0.48}},
    {"pita-mini-olive", 0.46, 0.74,0.25, {0.76,0.79,0.37}},
  })
  site("mangrove", terrain.grass, "0.009 * (moisture > 0.82) * (temperature > 32) * (elevation < 12)", {
    {"wetland-decal", 0.20, 0,0},
    {"asterisk-olive", 0.72,-0.40,0.06, {0.53,0.60,0.32}},
    {"flower-bush-blue-pink", 0.41, 0.34,-0.12, {0.46,0.83,0.89}, glow=true},
  })
end
site("salt", terrain.sand, "0.008 * (elevation < 5) * (moisture < 0.29)", {
  {crust, 0.48, 0,0, {1,0.98,0.89}},
  {shard, 0.49,-0.52,0.18, {1,1,1}},
  {shard, 0.34, 0.26,-0.17, {0.95,0.96,1}, offset=5},
})
site("ice-bloom", terrain.ice, "0.006 * (temperature < -11)", {
  {"small-rock-white", 0.67, 0,0.14, {0.46,0.65,0.86}},
  {shard, 0.68,-0.14,-0.06, {0.58,0.86,1}, offset=8},
  {shard, 0.40, 0.14,0.04, {0.26,0.68,0.94}, glow=true},
})
site("geothermal", terrain.volcanic, "0.006 * (moisture > 0.64)", {
  {"crater2-medium", 0.44, 0,0, {0.93,0.72,0.51}},
  {"puddle-decal", 0.19, 0,0, {0.65,1,0.96}},
  {lava, 0.17, 0,0, {0.28,0.71,0.57}, mask=2, glow=true},
})
site("obsidian", terrain["heat-1"], "0.013 * (moisture < 0.31)", {
  {"stone-decal-volcanic", 0.23, 0,0, {0.31,0.27,0.39}},
  {"small-rock-volcanic", 0.91, 0.14,-0.12, {0.24,0.21,0.33}},
  {shard, 0.65,-0.25,0.08, {0.45,0.37,0.62}, offset=7},
})
if additions[1] then data:extend(additions) end
