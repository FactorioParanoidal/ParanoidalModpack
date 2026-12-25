local raw = data.raw
if mods["aai-programmable-vehicles"] then
  for name, guns in pairs(bobmods.warfare.aai_loadouts or {}) do
    local spider = raw["spider-vehicle"][name]
    if spider and spider.guns and #spider.guns == 1 and spider.guns[1] == guns[1] then
      spider.guns = guns
    end
  end
  bobmods.warfare.aai_loadouts = nil

  -- AAI's chaingunner replaces the tank machine gun. Keep the Warfare
  -- loadout and only grant conversions that the AI generator actually made.
  local tank = raw.car.tank
  if mods["aai-vehicles-chaingunner"] and tank and aai_make_ai_vehicles then
    local guns = {"tank-cannon", "tank-machine-gun"}
    if not mods["aai-vehicles-flame-tank"] then guns[#guns + 1] = "tank-flamethrower" end
    tank.guns = guns
    aai_make_ai_vehicles(tank)
    local technology = raw.technology.tank
    if technology then
      -- Do not replace bonuses, prerequisites or unlocks from other mods.
      local effects, known = {}, {}
      for _, effect in ipairs(technology.effects or {}) do
        effects[#effects + 1] = effect
        if effect.type == "unlock-recipe" then known[effect.recipe] = true end
      end
      local function unlock(recipe)
        if raw.recipe[recipe] and not known[recipe] then
          effects[#effects + 1] = {type = "unlock-recipe", recipe = recipe}
          known[recipe] = true
        end
      end
      for _, name in ipairs({"tank", "cannon-shell", "explosive-cannon-shell", "cannon-shell-precision", "explosive-cannon-shell-precision"}) do
        unlock(name)
      end
      for _, gun in ipairs(guns) do
        unlock("tank-" .. gun)
        unlock("tank-" .. gun .. "-reverse")
      end
      technology.effects = effects
    end
  end
end

local friendly = settings.startup["shotguns-hit-friendly"]
if mods["combat-mechanics-overhaul"] and friendly and not friendly.value then
  local impact = require("prototypes.impact")
  impact.protect_allies(raw.projectile["bob-better-shotgun-projectile"])
  for _, kind in ipairs({"acid", "ap", "electric", "explosive", "flame", "plasma", "poison", "uranium"}) do
    impact.protect_allies(raw.projectile["bob-shotgun-" .. kind .. "-projectile"])
  end
end
