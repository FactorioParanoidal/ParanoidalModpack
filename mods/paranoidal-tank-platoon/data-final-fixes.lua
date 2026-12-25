local shared = require("prototypes.shared")
local specs = require("prototypes.tank-specs")

if mods.bobwarfare and mods["aai-programmable-vehicles"] and mods["aai-vehicles-chaingunner"] then
  shared.tank_unlocks()
end

-- Damage and shooting-speed research also improves the new ammo, mirroring the final bonuses of the
-- 75 mm cannon (autocannon, 88 mm, 128 mm) and of bullets (sniper rounds), as in Beta 8.
local mirrors = {
  ["cannon-shell"] = {"cannon-H1-shell", "cannon-H2-shell", "autocannon-shell"},
  ["bullet"] = {"Schall-sniper-bullet"},
}

for _, technology in pairs(data.raw.technology) do
  local effects = technology.effects
  if effects and (technology.name:match("^physical%-projectile%-damage%-") or technology.name:match("^weapon%-shooting%-speed%-")) then
    -- Track the two bonus types independently. Preserve an explicit bonus
    -- (even zero), and mirror all contributions from a split source bonus.
    local totals = {["ammo-damage"] = {}, ["gun-speed"] = {}}
    local donors = {}
    for _, effect in ipairs(effects) do
      local by_category, category = totals[effect.type], effect.ammo_category
      if by_category and category then
        if by_category[category] == nil and mirrors[category] then donors[#donors + 1] = effect end
        by_category[category] = (by_category[category] or 0) + effect.modifier
      end
    end
    for _, donor in ipairs(donors) do
      local by_category = totals[donor.type]
      for _, target in ipairs(mirrors[donor.ammo_category]) do
        if by_category[target] == nil then
          effects[#effects + 1] = {type = donor.type, ammo_category = target, modifier = by_category[donor.ammo_category]}
        end
      end
    end
  end
end

-- Keep the new tanks next to the vanilla tank in whatever crafting-menu row it ended up in.
local tank_item = data.raw["item-with-entity-data"]["tank"]
if tank_item then
  for _, spec in ipairs(specs) do
    for _, tier in ipairs(shared.tiers) do
      local item = data.raw["item-with-entity-data"][shared.tank_name(spec.class, tier)]
      if item then
        item.subgroup = tank_item.subgroup
        item.order = (tank_item.order or "") .. "-" .. spec.order .. "-" .. tier
      end
    end
  end
end
