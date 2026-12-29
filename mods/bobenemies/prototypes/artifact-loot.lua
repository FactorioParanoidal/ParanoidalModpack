-- The order of families is also the order of the independent colour rolls.
-- Secondary colours occur on behemoths and worms; only the last worm tier
-- has a third colour. Basic leviathans favour their own side of the table.
local families = {
  { name = "piercing",  colour = "blue",   second = "yellow", third = "red",    side = "biter" },
  { name = "electric",  colour = "orange", second = "purple", third = "green",  side = "spitter" },
  { name = "acid",      colour = "purple", second = "red",    third = "orange", side = "spitter" },
  { name = "explosive", colour = "yellow", second = "green",  third = "blue",   side = "biter" },
  { name = "poison",    colour = "green",  second = "orange", third = "yellow", side = "biter" },
  { name = "fire",      colour = "red",    second = "blue",   third = "purple", side = "spitter" },
}
local sides = { "biter", "spitter" }
local full, small = "bob-alien-artifact", "bob-small-alien-artifact"
local function drop(loot, name, minimum, maximum, probability)
  loot[#loot + 1] = {
    type = "item", name = name, amount_min = minimum, amount_max = maximum,
    independent_probability = probability,
  }
end

-- Only the original vanilla/early prototypes had optional loot lists.
local function ensure(entity)
  if entity.loot == nil then entity.loot = {} end
  return entity.loot
end

local function pair(units, prefix, name, minimum, maximum, probability)
  drop(units[prefix .. "-biter"].loot, name, minimum, maximum, probability)
  drop(units[prefix .. "-spitter"].loot, name, minimum, maximum, probability)
end

local function basic_leviathans(units, coloured, fragments)
  for _, side in ipairs(sides) do
    local loot = units["bob-leviathan-" .. side].loot
    if coloured then
      drop(loot, full, 2, 3)
      for _, family in ipairs(families) do
        drop(loot, full .. "-" .. family.colour, 1, 2, family.side == side and 0.75 or 0.25)
      end
    elseif fragments then
      drop(loot, full, 3, 10)
    else
      drop(loot, full, 5, 9)
    end
  end
end

local function basic_fragments(units, coloured)
  ensure(units["small-biter"])
  ensure(units["small-spitter"])
  for _, side in ipairs(sides) do drop(ensure(units["medium-" .. side]), small, 1, 1, 0.5) end
  for _, side in ipairs(sides) do drop(ensure(units["big-" .. side]), small, 1, 3, 0.75) end
  pair(units, "bob-huge", small, 2, 4)
  pair(units, "bob-giant", small, 3, 5)
  pair(units, "bob-titan", small, 5, 8)
  ensure(units["behemoth-biter"])
  ensure(units["behemoth-spitter"])
  for _, side in ipairs(sides) do
    local loot = units["behemoth-" .. side].loot
    if coloured then
      drop(loot, small, 5, 9)
      for _, family in ipairs(families) do
        if family.side == side then drop(loot, small .. "-" .. family.colour, 2, 4, 0.5) end
      end
    else
      drop(loot, small, 8, 12)
    end
  end
end

local function fragment_tier(units, coloured, tier, minimum, maximum, probability)
  for _, family in ipairs(families) do
    local name = coloured and small .. "-" .. family.colour or small
    pair(units, "bob-" .. tier .. "-" .. family.name, name, minimum, maximum, probability)
  end
end

local function faction_fragments(units, coloured)
  fragment_tier(units, coloured, "medium", 1, 1, 0.5)
  fragment_tier(units, coloured, "big", 1, 3, 0.75)
  fragment_tier(units, coloured, "huge", 2, 4)
  fragment_tier(units, coloured, "giant", 3, 5)
  fragment_tier(units, coloured, "titan", 5, 8)
  for _, family in ipairs(families) do
    for _, side in ipairs(sides) do
      local loot = units["bob-behemoth-" .. family.name .. "-" .. side].loot
      if coloured then
        drop(loot, small, 2, 5)
        drop(loot, small .. "-" .. family.colour, 5, 9)
        drop(loot, small .. "-" .. family.second, 1, 3, 0.5)
      else
        -- The piercing biter (not the spitter) has a distinct upper bound.
        local piercing = family.name == "piercing" and side == "biter"
        drop(loot, small, 8, piercing and 16 or 12)
      end
    end
  end
  for _, family in ipairs(families) do
    for _, side in ipairs(sides) do
      local loot = units["bob-leviathan-" .. family.name .. "-" .. side].loot
      if coloured then
        drop(loot, full, 1, 2)
        for _, other in ipairs(families) do
          local name = full .. "-" .. other.colour
          if other == family then drop(loot, name, 2, 3) else drop(loot, name, 1, 2, 0.4) end
        end
      else
        drop(loot, full, 3, 10)
      end
    end
  end
end

local function unit_loot(units, coloured, fragments)
  if fragments then
    bobmods.enemies.small_alien_artifacts = true
    basic_fragments(units, coloured)
  else
    pair(units, "bob-titan", full, 1, 2, 0.5)
    pair(units, "behemoth", full, 1, 2)
  end
  basic_leviathans(units, coloured, fragments)
  if fragments then
    faction_fragments(units, coloured)
  else
    for _, family in ipairs(families) do
      local name = coloured and full .. "-" .. family.colour or full
      pair(units, "bob-titan-" .. family.name, name, 1, 2, 0.5)
      pair(units, "bob-behemoth-" .. family.name, name, 1, 2)
      pair(units, "bob-leviathan-" .. family.name, name, 5, 9)
    end
  end
end

local function super_loot(loot, coloured, family)
  if not coloured then return drop(loot, full, 32, 84) end
  if family then drop(loot, full, 2, 10) else drop(loot, full, 20, 36) end
  for _, other in ipairs(families) do
    local name = full .. "-" .. other.colour
    if other == family then drop(loot, name, 20, 36) else drop(loot, name, 2, 10) end
  end
end

local function spawner_loot(spawners, coloured, supers)
  for _, side in ipairs(sides) do drop(ensure(spawners["bob-0-" .. side .. "-spawner"]), full, 5, 15) end
  for _, side in ipairs(sides) do drop(spawners["bob-" .. side .. "-spawner"].loot, full, 8, 22) end
  for _, family in ipairs(families) do
    local name = coloured and full .. "-" .. family.colour or full
    for _, side in ipairs(sides) do drop(spawners["bob-0-" .. family.name .. "-" .. side .. "-spawner"].loot, name, 5, 15) end
    for _, side in ipairs(sides) do drop(spawners["bob-" .. family.name .. "-" .. side .. "-spawner"].loot, name, 8, 22) end
  end
  if not supers then return end
  super_loot(spawners["bob-super-spawner"].loot, coloured)
  for _, family in ipairs(families) do
    super_loot(spawners["bob-" .. family.name .. "-super-spawner"].loot, coloured, family)
  end
end

local function basic_worm(loot, coloured, minimum, maximum, colour_max)
  drop(loot, full, minimum, maximum)
  if coloured then
    for _, family in ipairs(families) do drop(loot, full .. "-" .. family.colour, 1, colour_max, 0.5) end
  end
end

local function worm_loot(worms, coloured)
  drop(ensure(worms["small-worm-turret"]), full, 1, 3)
  drop(ensure(worms["medium-worm-turret"]), full, 2, 4)
  drop(ensure(worms["big-worm-turret"]), full, 3, 6)
  drop(worms["bob-huge-worm-turret"].loot, full, 4, 8)
  drop(worms["bob-giant-worm-turret"].loot, full, 5, 10)
  drop(worms["bob-titan-worm-turret"].loot, full, 6, 12)
  basic_worm(ensure(worms["behemoth-worm-turret"]), coloured, coloured and 5 or 9, coloured and 8 or 15, 2)
  basic_worm(worms["bob-leviathan-worm-turret"].loot, coloured, coloured and 8 or 14, coloured and 14 or 20, 3)

  for _, family in ipairs(families) do
    local suffix = "-" .. family.name .. "-worm-turret"
    local primary = full .. "-" .. family.colour
    local function tier(size, minimum, maximum, plain_min, plain_max, colour_min, colour_max, chance)
      local loot = worms["bob-" .. size .. suffix].loot
      if coloured then
        drop(loot, full, plain_min, plain_max, chance)
        drop(loot, primary, colour_min, colour_max)
      else
        drop(loot, full, minimum, maximum)
      end
      return loot
    end
    tier("small", 1, 3, 1, 1, 1, 2, 0.5)
    tier("medium", 2, 4, 1, 1, 1, 3)
    tier("big", 3, 6, 1, 2, 2, 4)
    tier("huge", 4, 8, 1, 3, 2, 6)
    tier("giant", 5, 10, 1, 4, 3, 7)
    tier("titan", 6, 12, 2, 4, 3, 9)
    local behemoth = tier("behemoth", 9, 15, 2, 6, 4, 10)
    if coloured then drop(behemoth, full .. "-" .. family.second, 1, 3, 0.5) end
    local leviathan = tier("leviathan", 14, 20, 2, 8, 5, 11)
    if coloured then
      drop(leviathan, full .. "-" .. family.second, 1, 3)
      drop(leviathan, full .. "-" .. family.third, 1, 3)
    end
  end
end

return function()
  local startup = settings.startup
  local coloured = startup["bobmods-enemies-enablenewartifacts"].value == true
  if startup["bobmods-enemies-aliensdropartifacts"].value == true then
    unit_loot(data.raw.unit, coloured, startup["bobmods-enemies-enablesmallartifacts"].value == true)
  end
  spawner_loot(data.raw["unit-spawner"], coloured, startup["bobmods-enemies-superspawner"].value == true)
  worm_loot(data.raw.turret, coloured)
end
