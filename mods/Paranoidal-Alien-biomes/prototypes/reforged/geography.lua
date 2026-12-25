-- Private data-stage index. The public all_tiles() still returns independent, mutable records.
-- An ore is a climate preference, never a request to find, move or create a field.
local biomes = require("prototypes/biome/biomes")
local map = require("scripts/geology-map")
local no_grass = settings.startup["alien-biomes-disable-vegetation"].value == "Enabled"
local signs = mods["RSO-reforged"] and settings.startup["alien-biomes-reforged-geology"].value
local economy = settings.startup["alien-biomes-reforged-atlas"].value == "economy"
local geo = {enabled = {mineral = {}, vegetation = {}}, tiles = {}}
local channels, assigned = {}, {}

-- Keep the existing medium scree channels. A few palettes used to span several ores;
-- partition just those decoratives, not mineable rocks or the probability expressions.
-- Host, sand host, matrix tint, inclusion tint, chip silhouette and face displacement.
local profiles = {
  ["angels-ore1"] = {land="purple", sand="purple", base={0.45,0.51,0.83}, chip={0.54,0.87,1},    blade=1,  x=-0.26},
  ["angels-ore2"] = {land="cream",  sand="tan",    base={1,0.82,0.45},    chip={1,0.93,0.64},    slab=7,   x=0.22},
  ["angels-ore3"] = {land="tan",                   base={0.39,0.69,0.53}, chip={0.60,1,0.74},    slab=8,   x=-0.14},
  ["angels-ore4"] = {land="grey",   sand="white",  base={0.82,0.89,0.95}, chip={1,1,0.98},       slab=10,  x=0.15},
  ["angels-ore5"] = {land="red",    sand="red",    base={0.85,0.38,0.30}, chip={1,0.56,0.32},    blade=9,  x=0.19},
  ["angels-ore6"] = {land="brown",  sand="brown",  base={0.66,0.42,0.27}, chip={0.97,0.67,0.40}, slab=13,  x=-0.28},
  coal            = {land="black",  sand="black",  base={0.27,0.29,0.33}, chip={0.47,0.50,0.56}, slab=2,   x=-0.14},
  volcanic        = {land="volcanic",              base={0.23,0.19,0.27}, chip={0.79,0.55,0.29}, blade=16, x=0.16},
}
local own_palette = {aubergine=true, violet=true, dustyrose=true, beige=true}

local function append(index, key, name)
  local list = index[key]
  if not list then list = {}; index[key] = list end
  list[#list + 1] = name
end

local function index_rock(name, biome, resource)
  local profile = profiles[resource]
  if not profile then return end
  local colour = biome.axis
  local slot
  if biome.group == "sand" then
    slot = "sand-medium-rock-" .. profile.sand
  else
    slot = "medium-rock-" .. (own_palette[colour] and colour or profile.land)
  end
  local channel = channels[slot]
  if not channel then
    channel = {profile = profile, tiles = {}}
    channels[slot] = channel
  end
  channel.tiles[#channel.tiles + 1] = name
  assigned[name] = true
end

for name, tile in pairs(biomes.tiles_all) do
  local biome = biomes.collapsed[name]
  local proto = data.raw.tile[name]
  if biome and proto and proto.autoplace and not (no_grass and tile.tags.grass) then
    for tag in pairs(tile.tags) do append(geo.tiles, tag, name) end
    local colour = biome.axis
    if tile.tags.volcanic then
      geo.enabled.volcanic = geo.enabled.volcanic or {}
      geo.enabled.volcanic[colour] = true
      if signs then index_rock(name, biome, "volcanic") end
    elseif tile.tags.grass or tile.tags.dirt or tile.tags.sand then
      local group = tile.tags.grass and "vegetation" or "mineral"
      if group == "mineral" then
        local variants = geo.enabled.mineral[colour] or {}
        geo.enabled.mineral[colour] = variants
        if tile.tags.dirt then variants.dirt = true end
        if tile.tags.sand then variants.sand = true end
      else
        geo.enabled[group][colour] = true
      end
      local resource = map.BY_COLOUR[colour]
      if signs and (mods["angelsrefining"] or resource == "coal") then index_rock(name, biome, resource) end
    end
  end
end

function geo.scree(id, original)
  if not signs then return original end
  local channel = channels[id]
  if channel then return channel.tiles, channel.profile end
  -- A disabled palette can leave a former mixed channel with no matching ore.
  -- Retain neutral ground (e.g. snow) but don't compete for reassigned tiles.
  local neutral = {}
  for _, name in ipairs(original) do
    if not assigned[name] then neutral[#neutral + 1] = name end
  end
  return neutral
end

function geo.accent(rock, profile, bases)
  -- Only selected frames carry an inclusion. Use a single tinted frame in economy mode;
  -- all source rectangles already belong to this rock atlas.
  for i = 1, #rock.pictures, economy and #rock.pictures or 6 do
    local face = rock.pictures[i]
    face.tint = profile.base
    if not economy then
      local chips = bases[profile.blade and "sand-small-rock" or "small-rock"].pictures
      local chip = table.deepcopy(chips[profile.blade or profile.slab])
      chip.scale = profile.blade and 0.43 or 0.36
      chip.shift = {face.shift[1] + profile.x, face.shift[2] + 0.06}
      chip.tint = profile.chip
      rock.pictures[i] = {layers = {face, chip}}
    end
  end
end

return geo
