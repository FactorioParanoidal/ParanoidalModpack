-- Native unlocked tips, no triggers, simulations or player state. Build the legend
-- from the same soil table as RSO, with only the colours available in this profile.
local map = require("scripts/geology-map")
local category = "pab-field-guide"
local entries = {{type="tips-and-tricks-item-category", name=category, order="c-b[nauvis]"}}
local function page(id, icon, text)
  local title = id == category
  entries[#entries + 1] = {
    type="tips-and-tricks-item", name=id, category=category, order=tostring(#entries),
    is_title=title, indent=title and 0 or 1, starting_status="unlocked",
    tag="[img=" .. icon .. "]", localised_description=text,
  }
end

local function add(text, part, separator)
  if text[2] then text[#text + 1] = separator or "\n\n" end
  text[#text + 1] = part
end

local function label(id)
  local source = data.raw.resource[id]
  if source and data.raw["noise-expression"]["alien-biomes-geology-" .. id] then
    return {"", "[img=entity/" .. id .. "] ", source.localised_name or {"entity-name." .. id}}
  end
end

local function key_for(name, tags)
  if tags.volcanic then return "volcanic" end
  if tags.grass or tags.sand or tags.dirt then return name:match("^[^-]+%-([^-]+)%-") end
end

local function legend(natural)
  local text = {""}
  if not (mods["RSO-reforged"] and settings.startup["alien-biomes-reforged-geology"].value) then return text end
  local colours, names, order = {}, {}, {}
  local present = {}
  for name, tile in pairs(natural) do
    local colour = key_for(name, tile.tags)
    if colour and data.raw.tile[name].autoplace then present[colour] = true end
  end
  for _, colour in ipairs(map.ORDER) do
    local ore = map.BY_COLOUR[colour]
    if present[colour] and ore then
      if not colours[ore] then
        colours[ore], names[ore] = {""}, label(ore)
        if names[ore] then order[#order + 1] = ore end
      end
      add(colours[ore], {"alien-biomes." .. colour}, ", ")
    end
  end
  table.sort(order)
  for _, ore in ipairs(order) do
    add(text, {"pab-field." .. ore, names[ore], colours[ore]}, "\n")
  end
  if present.volcanic then
    local fluids = {""}
    for _, id in ipairs(map.VOLCANIC) do
      local name = label(id)
      if name then add(fluids, name, ", ") end
    end
    if fluids[2] then
      names.volcanic = fluids
      add(text, {"pab-field.volcanic", fluids}, "\n")
    end
  end
  -- A hint on the terrain, not a sensor for the player's position. Never label
  -- artificial meadows, ice or foreign tiles with a deposit prediction.
  for name, tile in pairs(natural) do
    local colour = key_for(name, tile.tags)
    local resource = names[map.BY_COLOUR[colour] or colour]
    local proto = data.raw.tile[name]
    if resource and proto.autoplace and not proto.localised_description then
      proto.localised_description = {"pab-field.prospect", resource}
    end
  end
  return text
end

local function survey()
  local text = {"", {"pab-field.start"}}
  local province = settings.startup["rso-province-weight"]
  if province and province.value > 1 then add(text, {"pab-field.province", tostring(province.value)}) end
  local ring = settings.startup["rso-guaranteed-ring"]
  if ring and ring.value then add(text, {"pab-field.ring"}) end
  local distance = settings.startup["rso-distance-composition"]
  if distance and distance.value then add(text, {"pab-field.distance"}) end
  local radar = mods.OreRadar and data.raw.radar["ore-radar"]
  if radar then add(text, {"pab-field.radar", {"ore-radar.mode-survey"}}) end
  page("pab-survey", radar and "entity/ore-radar" or "item/radar", text)
end

local function speed(tile)
  return tostring(math.floor(100 * data.raw.tile[tile].walking_speed_modifier + 0.5))
end

-- A thousand tiles over a minute. Use the actual post-cap rates of both surfaces.
local function area_rate(tile)
  local amount = string.format("%.3f", tile.absorptions_per_second.pollution * 60000)
  local whole, fraction = amount:match("^(.*)[.,](%d+)$")
  fraction = fraction:gsub("0+$", "")
  if fraction == "" then return whole end
  return {"pab-field.decimal", whole, fraction}
end

return function(natural)
  local signs = legend(natural)
  local summary = signs[2] and {"pab-field.climate", tostring(map.MULTIPLIER)} or {"pab-field.no-bias"}
  page(category, "item/stone", {"pab-field.intro", summary})
  if signs[2] then
    local economy = settings.startup["alien-biomes-reforged-atlas"].value == "economy"
    page("pab-rocks", "item/coal", {"pab-field.legend", signs, {economy and "pab-field.tint" or "pab-field.chips"}})
  end
  if mods["RSO-reforged"] then survey() end

  local routes = {"", {"pab-field.roads"}}
  local ford = natural["water-shallow"] or natural["water-mud"]
  if ford then add(routes, {"pab-field.ford", speed(ford.name)}) end
  if natural["frozen-snow-7"] then
    add(routes, {"pab-field.ice", speed("frozen-snow-1"), speed("frozen-snow-3"), speed("frozen-snow-7")})
  end
  for colour in pairs(alien_biomes.spec.volcanic.axes) do
    local hot = "volcanic-" .. colour .. "-heat-4"
    if natural[hot] then add(routes, {"pab-field.heat", speed(hot)}); break end
  end
  page("pab-routes", "item/stone-brick", routes)

  local sites = {""}
  for _, site in ipairs({"tundra", "ice-bloom", "salt", "oasis", "mangrove", "geothermal", "obsidian"}) do
    local deco = data.raw["optimized-decorative"]["pab-" .. site]
    if deco and deco.autoplace then add(sites, {"pab-field." .. site}, "\n") end
  end
  if sites[2] then page("pab-landmarks", "item/stone", {"pab-field.sites", sites}) end

  local vegetation = settings.startup["alien-biomes-disable-vegetation"].value ~= "Enabled"
  local soil = {"", {vegetation and "pab-field.soil" or "pab-field.barren"}}
  local tile, path = data.raw.tile["angels-bio-tile"], data.raw.tile["stone-path"]
  if tile and path and data.raw.item[tile.name] then
    add(soil, {"pab-field.bio-tile", area_rate(tile), area_rate(path)})
  end
  if vegetation and natural["vegetation-green-grass-3"] and data.raw["mod-data"] and data.raw["mod-data"]["pab-meadows"] then
    add(soil, {"pab-field.fertiliser"})
  end
  page("pab-ecosystems", "item/wood", soil)
  data:extend(entries)
end
