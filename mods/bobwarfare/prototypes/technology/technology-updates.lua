local raw = data.raw
local tech, technologies = bobmods.lib.tech, raw.technology
local cost = require("__boblibrary__/equipment-cost")
local gate = cost.gate
local function remove_pack(name, pack)
  if technologies[name] then tech.remove_science_pack(name, pack) end
end
local function unlock(name, recipes)
  if not technologies[name] then return end
  for _, recipe in ipairs(recipes) do if raw.recipe[recipe] then tech.add_recipe_unlock(name, recipe) end end
end
remove_pack("follower-robot-count-5", "production-science-pack")
remove_pack("artillery", "utility-science-pack")
cost.remove_gate("artillery", "military-4")
gate("artillery", "processing-unit")
gate("artillery", "concrete")
gate("bob-artillery-turret-2", "military-4")
gate("bob-artillery-wagon-2", "military-4")

-- Columns are bullets, shotgun shells and rockets. Never build these IDs
-- from the colour: piercing, HE and fire use different names per weapon.
local ammo = {
  {color = "blue", "bob-ap-bullets", "bob-shotgun-ap-shells", "bob-piercing-rocket", shells = "bob-titanium-processing"},
  {color = "orange", "bob-electric-bullets", "bob-shotgun-electric-shells", "bob-electric-rocket"},
  {color = "purple", "bob-acid-bullets", "bob-shotgun-acid-shells", "bob-acid-rocket", rocket = "bob-nitrogen-processing"},
  {color = "yellow", "bob-he-bullets", "bob-shotgun-explosive-shells", "bob-explosive-rocket", shells = "explosives",
    artillery = "bob-explosive-artillery-shells"},
  {color = "green", "bob-poison-bullets", "bob-shotgun-poison-shells", "bob-poison-rocket", artillery = "bob-poison-artillery-shells"},
  {color = "red", "bob-flame-bullets", "bob-shotgun-flame-shells", "bob-flame-rocket", shells = "flammables",
    artillery = "bob-fire-artillery-shells"},
}
local plasma = {"bob-plasma-bullets", "bob-shotgun-plasma-shells", "bob-plasma-rocket"}
local basic = {"bob-bullets", "bob-shotgun-shells", "bob-rocket"}
local alien = "bob-alien-research"
local function colored_cost(name, color)
  if not name or not technologies[name] or not technologies[name].unit then return end
  tech.set_science_packs(name, {{"bob-science-pack-gold", 1}, {"bob-alien-science-pack-" .. color, 1}})
end
if cost.alien_family() then
  for _, row in ipairs(ammo) do
    for _, name in ipairs(row) do colored_cost(name, row.color) end
    colored_cost(row.artillery, row.color)
  end
  cost.science("bob-plasma-turrets-4", "yellow", "orange", "space")
  for _, name in ipairs(plasma) do cost.science(name, "blue", "orange", "purple", "yellow", "green", "red") end
end
for column, name in ipairs(plasma) do
  if technologies[alien] then
    gate(name, basic[column])
    gate(name, alien)
  else
    for _, row in ipairs(ammo) do gate(name, row[column]) end
  end
end
for _, row in ipairs(ammo) do
  if row.artillery then gate(row.artillery, alien) end
  local parent = "bob-alien-" .. row.color .. "-research"
  if not technologies[parent] then
    if row.shells then gate(row[1], row.shells); gate(row[2], row.shells) end
    if row.rocket then gate(row[3], row.rocket) end
    parent = alien
    if row.color == "orange" and not technologies[alien] then parent = "bob-gold-processing" end
  end
  for _, name in ipairs(row) do gate(name, parent) end
end
unlock("military-3", {"bob-rifle", "bob-sniper-rifle", "bob-fire-capsule"})
unlock("uranium-ammo", {"bob-uranium-bullet-projectile", "bob-uranium-bullet", "bob-shotgun-uranium-shell"})
gate("uranium-ammo", "bob-bullets")
gate("uranium-ammo", "bob-shotgun-shells")

-- Technologies can inherit a common effect list. Append to a private array
-- and leave existing contributions (including other mods' bonuses) intact.
local function effects(name, build)
  local research = technologies[name]
  if not research then return end
  local list = {}
  for index, row in ipairs(research.effects or {}) do list[index] = row end
  local count = #list
  build(list)
  if #list > count then research.effects = list end
end
local function ammo_effect(list, kind, category, amount)
  if raw["ammo-category"][category] then
    list[#list + 1] = {type = kind, ammo_category = category, modifier = amount}
  end
end
local function turrets(list, stem, first, last, amount)
  for tier = first, last do
    local name = stem .. tier
    if raw["ammo-turret"][name] then list[#list + 1] = {type = "turret-attack", turret_id = name, modifier = amount} end
  end
end
local artillery = {[5] = 0.9, [6] = 1.3, [7] = 1}
for level, bonus in ipairs({0.1, 0.1, 0.2, 0.2, 0.2, 0.4, 0.7}) do
  effects("physical-projectile-damage-" .. level, function(list)
    turrets(list, "bob-gun-turret-", 2, 5, bonus)
    turrets(list, "bob-sniper-turret-", 1, 3, bonus)
    if artillery[level] then ammo_effect(list, "ammo-damage", "artillery-shell", artillery[level]) end
  end)
end
local function laser(stem, first, kind, bonuses)
  for i, bonus in ipairs(bonuses) do
    effects(stem .. (first + i - 1), function(list) ammo_effect(list, kind, "bob-laser-rifle", bonus) end)
  end
end
laser("laser-weapons-damage-", 1, "ammo-damage", {0.2, 0.2, 0.3, 0.4, 0.5, 0.7, 0.7})
laser("laser-shooting-speed-", 3, "gun-speed", {0.3, 0.4, 0.4, 0.5, 0.5})
for level = 1, 3 do remove_pack("laser-weapons-damage-" .. level, "chemical-science-pack") end
for level = 1, 2 do remove_pack("laser-shooting-speed-" .. level, "chemical-science-pack") end
for _, name in ipairs({"laser", "laser-turret"}) do
  remove_pack(name, "chemical-science-pack")
  cost.remove_gate(name, "chemical-science-pack")
end
if technologies["laser-turret"] then tech.set_science_pack_count("laser-turret", 100) end
if mods.boblogistics then
  for _, kind in ipairs({"gun", "laser", "flamethrower"}) do
    remove_pack("bob-robot-" .. kind .. "-drones", "chemical-science-pack")
  end
end
