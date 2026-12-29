local raw = data.raw
local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local routes = require("prototypes.routes")
local active = routes.active
local space = mods["space-age"]
local silo, landing, part = "rocket-silo", "cargo-landing-pad", "rocket-part"
local shield, tiles = "bob-heat-shield", "bob-heat-shield-tile"
local function item(name, amount) return {type = "item", name = name, amount = amount} end
local function patch(name, changes)
  local recipe = raw.recipe[name]
  local bill = api.prepare_changes(recipe, changes)
  if not bill then return false end
  recipe.ingredients = bill
  return true
end
local function replace(name, old, new)
  return raw.recipe[name] and raw.item[new] and api.replace_ingredient(name, old, new, "item")
end
local function gated(name, old, new, owner, gate, former)
  if not (raw.technology[owner] and active(gate) and replace(name, old, new)) then return false end
  tech.add_prerequisite(owner, gate)
  if former then tech.remove_prerequisite(owner, former) end
  return true
end

-- Only set the Revamp rows. Preserve separately installed components, e.g.
-- the advanced processor, and do not leave half a silo bill on a failed merge.
local heat = active(shield) and routes.produces(tiles, "item")
if heat and raw.technology[silo] then
  local silo_changed = raw.recipe[silo] and patch(silo, {
    {"set", item("steel-plate", 500)}, {"set", item("concrete", 200)}, {"set", item("pipe", 50)},
    {"set", item("processing-unit", 50)}, {"set", item("electric-engine-unit", 100)},
    {"add", item("low-density-structure", 50)}, {"add", item(tiles, 100)},
  })
  if silo_changed then
    replace(silo, "pipe", "bob-titanium-pipe")
    if not space and raw.item["bob-nitinol-alloy"] and active("bob-nitinol-processing") then
      gated(silo, "steel-plate", "bob-nitinol-alloy", silo, "bob-nitinol-processing")
    elseif gated(silo, "steel-plate", "bob-titanium-plate", silo, "bob-titanium-processing") then
      replace(landing, "steel-plate", "bob-titanium-plate")
      if space then
        replace("space-platform-starter-pack", "steel-plate", "bob-titanium-plate")
        replace("space-platform-foundation", "steel-plate", "bob-titanium-plate")
      end
    end
    tech.add_prerequisite(silo, shield)
  end
  local pad = patch(landing, {{"add", item(tiles, 100)}, {"add", item("electric-engine-unit", 40)}})
  local parts = {}
  if not space and raw.item["bob-tungsten-pipe"] then parts[1] = {"add", item("bob-tungsten-pipe", 30)}
  elseif raw.item["bob-titanium-pipe"] then parts[1] = {"add", item("bob-titanium-pipe", 10)} end
  parts[#parts + 1] = {"add", item(tiles, 10)}
  -- Each bill can succeed independently. Always try the part, even if the
  -- silo or pad already secured the heat shield prerequisite.
  local part_changed = patch(part, parts)
  if not silo_changed and (part_changed or pad) then tech.add_prerequisite(silo, shield) end
end
if heat then
  gated(tiles, "steel-plate", "bob-silicon-nitride", shield, "bob-ceramics", "steel-processing")
  if space then
    if tech.remove_science_pack(shield, "production-science-pack") then tech.remove_prerequisite(shield, "production-science-pack") end
    gated(tiles, "plastic-bar", "bob-invar-alloy", shield, "bob-invar-processing", "plastics")
  else
    gated(tiles, "plastic-bar", "tungsten-carbide", shield, "bob-tungsten-processing", "plastics")
  end
end
local structure = "low-density-structure"
if gated(structure, "steel-plate", "bob-titanium-plate", structure, "bob-titanium-processing") then
  tech.remove_prerequisite(structure, "advanced-material-processing")
end
gated(structure, "copper-plate", "bob-aluminium-plate", structure, "bob-aluminium-processing")

-- Do not remove solar power or accumulator research merely because an item
-- prototype survived. The receiving recipe must accept its actual replacement.
local satellite = raw.recipe.satellite
if satellite and raw.technology[silo] then
  local rtg = "bob-rtg"
  if active(rtg) and routes.produces(rtg, "item") and patch(satellite.name, {
      {"set", item("accumulator", 50)}, {"remove", "solar-panel"}, {"add", item(rtg, 10)},
    }) then
    tech.add_prerequisite(silo, rtg)
    tech.remove_prerequisite(silo, "solar-energy")
  elseif routes.produces("bob-solar-panel-3", "item") then
    gated(satellite.name, "solar-panel", "bob-solar-panel-3", silo, "bob-solar-energy-3", "solar-energy")
  end
  if routes.produces("bob-battery-3", "item") then
    gated(satellite.name, "accumulator", "bob-battery-3", silo, "bob-battery-3", "electric-energy-accumulators")
  end
  if routes.produces("bob-radar-5", "item") then
    gated(satellite.name, "radar", "bob-radar-5", silo, "bob-radar-5", "radar")
  end
  replace(satellite.name, "processing-unit", "bob-advanced-processing-unit")
end
if mods.recycler then
  local reverse = {tiles, landing, structure, silo}
  if space then
    reverse[#reverse + 1] = "space-platform-foundation"
    reverse[#reverse + 1] = "space-platform-starter-pack"
  elseif satellite then reverse[#reverse + 1] = satellite.name end
  api.update_recycling_recipe(reverse)
end
