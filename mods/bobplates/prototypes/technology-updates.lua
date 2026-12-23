local raw, tech = data.raw, bobmods.lib.tech
local technologies, recipes = raw.technology, raw.recipe
local function active(name)
  local t = technologies[name]
  return t and not t.hidden and t.enabled ~= false
end
local function unlock(name, ...)
  tech.add_recipe_unlocks(name, {...})
end
local function require_all(name, ...)
  if not technologies[name] then return end
  for _, prerequisite in ipairs({...}) do
    if technologies[prerequisite] then tech.add_prerequisite(name, prerequisite) end
  end
end
local function metal(name, ...)
  unlock("bob-" .. name .. "-processing", ...)
end

-- Early lubricant and electric engines; chemistry precedes oil in this tree.
tech.replace_prerequisite("lubricant", "advanced-oil-processing", "oil-processing")
tech.remove_science_pack("lubricant", "chemical-science-pack")
tech.remove_science_pack("electric-engine", "chemical-science-pack")
require_all("robotics", "chemical-science-pack")
tech.redirect_recipe_unlocks("oil-processing", "flammables", {"solid-fuel-from-petroleum-gas"})
for _, oil in ipairs({"light-oil", "heavy-oil"}) do
  tech.redirect_recipe_unlocks("advanced-oil-processing", "flammables", {"solid-fuel-from-" .. oil})
end
if bobmods.greenhouse then tech.remove_prerequisite("bob-polishing", "plastics") end
if bobmods.electronics then
  require_all("bob-air-compressor-1", "electronics")
  require_all("bob-water-bore-1", "electronics")
end
if technologies["oil-processing"] then tech.remove_recipe_unlock("oil-processing", "chemical-plant") end
if technologies["sulfur-processing"] and technologies["oil-processing"] then
  tech.remove_prerequisite("sulfur-processing", "oil-processing")
  tech.add_prerequisite("oil-processing", "sulfur-processing")
end
require_all("sulfur-processing", "bob-chemical-processing-2", "bob-nickel-processing")
tech.redirect_recipe_unlocks("sulfur-processing", "oil-processing", {"sulfur"})
unlock("sulfur-processing", "bob-sulfur-2", "bob-sulfur-3", "bob-sulfuric-acid-2", "bob-sulfuric-acid-3",
  "bob-sulfur-dioxide", "bob-hydrogen-sulfide", "bob-sodium-hydroxide-sink")
unlock("oil-processing", "bob-oil-processing", "bob-resin-oil", "bob-liquid-fuel")
unlock("advanced-oil-processing", "bob-enriched-fuel", "bob-petroleum-gas-cracking", "bob-coal-cracking")
unlock("plastics", "bob-synthetic-wood")

unlock("steel-processing", "bob-steel-gear-wheel", "bob-steel-bearing-ball", "bob-steel-bearing")
metal("nickel", "bob-nickel-plate")
metal("zinc", "bob-zinc-plate", "bob-gunmetal-alloy")
metal("lead", "bob-lead-oxide", "bob-lead-oxide-2", "bob-lead-plate-2", "bob-silver-from-lead", "bob-silver-plate")
require_all("bob-lead-processing", "bob-nickel-processing")
metal("aluminium", "bob-alumina", "bob-aluminium-plate")
metal("gold", "bob-gold-plate")
metal("silicon", "bob-silicon-plate", "bob-silicon-wafer", "bob-silicon-powder")
metal("brass", "bob-brass-alloy", "bob-brass-gear-wheel")
metal("titanium", "bob-titanium-plate", "bob-titanium-gear-wheel", "bob-titanium-bearing-ball", "bob-titanium-bearing")
require_all("bob-titanium-processing", "lubricant")
metal("tungsten", "bob-tungstic-acid", "bob-tungsten-oxide", "bob-powdered-tungsten", "tungsten-plate",
  "bob-copper-tungsten-alloy", "tungsten-carbide", "bob-tungsten-gear-wheel")
metal("invar", "bob-invar-alloy")
metal("nitinol", "bob-nitinol-alloy", "bob-nitinol-gear-wheel", "bob-nitinol-bearing-ball", "bob-nitinol-bearing")
metal("cobalt", "bob-cobalt-oxide", "bob-cobalt-oxide-from-copper", "bob-cobalt-plate", "bob-cobalt-steel-alloy",
  "bob-cobalt-steel-gear-wheel", "bob-cobalt-steel-bearing-ball", "bob-cobalt-steel-bearing")

local lithium = {"bob-lithium-chloride", "bob-lithium-perchlorate"}
if not mods["space-age"] then
  metal("lithium", "lithium-plate", lithium[1], lithium[2])
else
  -- parts-recipe swaps the two cell chemistries, not the entire technologies.
  -- In particular effects added by equipment mods are not battery unlocks.
  local second, third = "bob-battery-2", "bob-battery-3"
  local silver = {"bob-silver-oxide", "bob-silver-nitrate"}
  local cobalt = "bob-lithium-cobalt-oxide"
  local cryo = "cryogenic-science-pack"
  if active(second) and active(third) and technologies[third].unit and recipes[second] and recipes[third]
      and recipes[silver[1]] and recipes[silver[2]] and recipes[cobalt] and technologies[cryo]
      and technologies["bob-nitrogen-processing"] and technologies["bob-electrolysis-2"]
      and technologies["bob-zinc-processing"] and technologies["bob-cobalt-processing"]
      and tech.add_new_science_pack(third, cryo, 1) then
    tech.remove_prerequisite(second, "bob-lithium-processing")
    tech.remove_prerequisite(second, "bob-cobalt-processing")
    require_all(second, "battery", "bob-nitrogen-processing", "bob-electrolysis-2", "bob-zinc-processing", "chemical-science-pack")
    for _, old in ipairs({"bob-nitrogen-processing", "bob-electrolysis-2", "bob-zinc-processing", "production-science-pack"}) do
      tech.remove_prerequisite(third, old)
    end
    require_all(third, second, cryo, "bob-cobalt-processing")
    tech.redirect_recipe_unlocks(third, second, silver)
    tech.redirect_recipe_unlocks(second, third, {cobalt})
    unlock(second, second)
    unlock(third, third)
  end
  local old = technologies["bob-lithium-processing"]
  if tech.redirect_recipe_unlocks("bob-lithium-processing", "lithium-processing", lithium) and old
      and not (old.effects and next(old.effects)) and technologies[cryo] then
    tech.hide(old.name)
  end
end

-- Tools and their matching research have independent producer gates. Keep
-- the all-colours pack gate, but never index a missing or trigger-only unit.
local colours = {"blue", "orange", "purple", "yellow", "green", "red"}
local tools, gold = raw.tool or {}, "bob-science-pack-gold"
local complete = tools[gold] ~= nil
for _, colour in ipairs(colours) do
  if not tools["bob-alien-science-pack-" .. colour] then complete = false end
end
for _, colour in ipairs(colours) do
  local name = "bob-alien-" .. colour .. "-research"
  local t = technologies[name]
  if t then
    require_all(name, "bob-alien-research")
    if complete and t.unit then tech.set_science_packs(name, {{gold, 1}, {"bob-alien-science-pack-" .. colour, 1}}) end
  end
end
tech.remove_science_pack("nuclear-fuel-reprocessing", "production-science-pack")
tech.remove_prerequisite("nuclear-fuel-reprocessing", "production-science-pack")
require_all("engine", "automation")
if settings.startup["bobmods-plates-groundwater"].value then
  if not mods["space-age"] then unlock("bob-water-bore-1", "bob-lithia-water") end
  unlock("bob-water-bore-1", "bob-ground-water")
  if settings.startup["bobmods-plates-purewater"].value then unlock("bob-water-bore-1", "bob-pure-water-pump") end
end
if mods["Nuclear Fuel"] then
  tech.replace_prerequisite("bobingabout-enrichment-process", "kovarex-enrichment-process", "production-science-pack")
end
if mods["space-age"] then
  local target, source = "tungsten-carbide", "bob-tungsten-processing"
  if active(target) and tech.add_recipe_unlocks(target, {"bob-carbon-from-acid"}, true) then
    tech.remove_recipe_unlock(target, "carbon")
  end
  if technologies[source] then
    tech.add_new_science_pack(source, "space-science-pack", 1)
    tech.add_new_science_pack(source, "metallurgic-science-pack", 1)
    require_all(source, "metallurgic-science-pack")
    if tech.redirect_recipe_unlocks(source, target, {"bob-tungstic-acid", "bob-tungsten-oxide", "bob-powdered-tungsten"}) then
      -- Space Age owns both final products; do not make a second route here.
      tech.remove_recipe_unlock(source, "tungsten-plate")
      tech.remove_recipe_unlock(source, "tungsten-carbide")
    end
  end
end
