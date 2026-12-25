local raw = data.raw
local impact = require("prototypes.impact")
impact.forms(raw.ammo["piercing-rounds-magazine"], impact.pierce)
local pellet = raw.projectile["piercing-shotgun-pellet"]
if pellet and pellet.action then
  pellet.action = table.deepcopy(pellet.action)
  impact.pierce(pellet)
end
local uranium = raw.ammo["uranium-rounds-magazine"]
if uranium then uranium.magazine_size = 25 end
impact.forms(raw.ammo["artillery-shell"], function(form) form.clamp_position = true end)
local artillery = raw["artillery-turret"] and raw["artillery-turret"]["artillery-turret"]
if artillery then artillery.ammo_stack_limit = 50 end

-- Protect tankotron legs and AAI convoys from direct hits, not splash.
for _, name in ipairs({"cannon-projectile", "explosive-cannon-projectile", "uranium-cannon-projectile", "explosive-uranium-cannon-projectile"}) do
  if raw.projectile[name] then raw.projectile[name].force_condition = "not-same" end
end

-- Warfare's AAI resistance profiles. Each car gets private rows, and an
-- optional tier never implies that the rest of the miner family exists.
local function resist(kind, flat, percent)
  return {type = kind, decrease = flat, percent = percent}
end
local function armour(name, ...)
  local car = raw.car[name]
  if not car then return end
  local profile = {...}
  profile[#profile + 1] = resist("bob-plasma", 15, 50)
  car.resistances = profile
end
armour("vehicle-hauler", resist("fire", 5, 40), resist("physical", nil, 25), resist("impact", 50, 60), resist("acid", nil, 25))
armour("vehicle-chaingunner", resist("fire", nil, 50), resist("physical", 5, 25), resist("impact", 40, 40), resist("acid", nil, 25))
armour("vehicle-warden", resist("fire", 5, 40), resist("poison", 5, 50), resist("physical", 5, 30), resist("impact", 50, 50),
  resist("explosion", 10, 30), resist("acid", 5, 60), resist("electric", nil, 20), resist("laser", nil, 40))
local function tank(name, fire, electric)
  armour(name, fire, resist("poison", 5, 50), resist("physical", 15, 45), resist("impact", 50, 70),
    resist("explosion", 20, 60), resist("acid", 5, 60), electric, resist("laser", nil, 20))
end
tank("vehicle-laser-tank", resist("fire", 5, 40), resist("electric", 7, 25))
tank("vehicle-flame-tank", resist("fire", nil, 100), resist("electric", 10, 30))
armour("vehicle-flame-tumbler", resist("fire", 30, 99), resist("poison", 3, 40), resist("physical", 5, 25), resist("impact", 50, 90),
  resist("explosion", 10, 30), resist("acid", 5, 35), resist("electric", nil, 20))
armour("ironclad", resist("fire", 12, 60), resist("physical", 15, 60), resist("impact", 50, 80),
  resist("explosion", 20, 70), resist("acid", 15, 50), resist("electric", 15, 50))

local function miner(tier, thermal, chemical, physical, blast)
  local name = tier == 1 and "vehicle-miner" or "vehicle-miner-mk" .. tier
  if not raw.car[name] then return end
  local percent = 30 + 10 * tier
  local profile = {
    resist("fire", thermal, percent), resist("poison", chemical, percent),
    resist("physical", physical, percent - 20), resist("impact", 50, 60),
  }
  if blast then profile[#profile + 1] = resist("explosion", nil, blast) end
  profile[#profile + 1] = resist("acid", chemical, percent)
  profile[#profile + 1] = resist("electric", thermal, percent)
  if blast then profile[#profile + 1] = resist("laser", nil, blast) end
  armour(name, table.unpack(profile))
end
miner(1, 5, 4, 3)
miner(2, 7, 6, 7, 20)
miner(3, 10, 8, 12, 30)
miner(4, 15, 10, 18, 40)
miner(5, 20, 12, 25, 60)

-- AAI generates AI variants for each gun. Save the actual loadouts rather
-- than rebuilding them from a second hard-coded list in the final phase.
if mods["aai-programmable-vehicles"] then
  local saved = {}
  for _, name in ipairs({"bob-tankotron", "bob-heavy-spidertron"}) do
    local spider = raw["spider-vehicle"][name]
    if spider and spider.guns and spider.guns[2] then
      saved[name] = spider.guns
      spider.guns = {spider.guns[1]}
    end
  end
  bobmods.warfare.aai_loadouts = saved
end
