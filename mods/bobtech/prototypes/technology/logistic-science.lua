-- Only the entry points of most research lines have a direct pack gate.
-- Keep the later levels' separate prices and inherited prerequisites.
local technologies, tech = data.raw.technology, bobmods.lib.tech
local advanced = "bob-advanced-logistic-science-pack"
local production, utility = "production-science-pack", "utility-science-pack"
if not bobmods.tech.advanced_logistic_science then
  tech.hide(advanced)
  return
end
if not (technologies[advanced] and bobmods.lib.item.exists("item", advanced)) then return end

local function substitute(name, old, gate)
  local target = technologies[name]
  if not (target and target.unit) then return end
  if not tech.replace_science_pack(name, old, advanced) then
    -- Some integrations have already changed the cost, but not the gate.
    local present = false
    for _, row in ipairs(target.unit.ingredients or {}) do
      if row[1] == old then return end
      if row[1] == advanced then present = true end
    end
    if not present then return end
  end
  if gate then tech.replace_prerequisite(name, gate, advanced) end
  return true
end

local function series(stem, first, last, old, change_gate)
  for tier = first, last do
    substitute(stem .. tier, old, change_gate and tier == first and old or nil)
  end
end

-- This line intentionally discards the old amount and adds exactly one.
if technologies["logistic-system"] and tech.add_science_pack("logistic-system", advanced, 1) then
  tech.remove_science_pack("logistic-system", utility)
  tech.remove_prerequisite("logistic-system", utility)
  tech.add_prerequisite("logistic-system", advanced)
end
series("braking-force-", 3, 7, production, true)
if substitute("elevated-rail", production, production) then tech.add_prerequisite("elevated-rail", "railway") end
series("inserter-capacity-bonus-", 4, 7, production, true)
if substitute("worker-robots-speed-3", utility) then
  tech.remove_prerequisite("worker-robots-speed-3", utility)
  tech.add_prerequisite("worker-robots-speed-3", advanced)
  tech.replace_prerequisite("worker-robots-speed-3", production, advanced)
end
substitute("worker-robots-speed-4", utility)
if substitute("worker-robots-speed-5", production) then
  tech.remove_prerequisite("worker-robots-speed-5", production)
  tech.add_prerequisite("worker-robots-speed-5", utility)
end
substitute("worker-robots-speed-6", production)
series("worker-robots-storage-", 2, 3, production, true)

local disabled = settings.startup["bobmods-logistics-disableroboports"]
local combined = not (mods["boblogistics"] and disabled and disabled.value)
local function ports(standard3, standard4, modular)
  if combined then
    substitute(standard3, utility, utility)
    substitute(standard4, utility)
  end
  series(modular, 3, 4, utility, not combined)
end
if mods["bobequipment"] then
  ports("bob-personal-roboport-mk3-equipment", "bob-personal-roboport-mk4-equipment", "bob-personal-roboport-modular-equipment-")
elseif substitute("personal-roboport-mk2-equipment", utility, utility) then
  tech.add_prerequisite("personal-roboport-mk2-equipment", "processing-unit")
  tech.add_prerequisite("personal-roboport-mk2-equipment", "low-density-structure")
end
if mods["bobvehicleequipment"] then
  ports("bob-vehicle-roboport-equipment-3", "bob-vehicle-roboport-equipment-4", "bob-vehicle-roboport-modular-equipment-")
end
if mods["bobwarfare"] then
  substitute("destroyer", utility, "military-4")
  local robots = settings.startup["bobmods-warfare-robotupdate"]
  if robots and robots.value then substitute("bob-laser-robot", utility) end
end
