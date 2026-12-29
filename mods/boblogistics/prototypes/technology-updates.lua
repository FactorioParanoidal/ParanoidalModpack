local tech = bobmods.lib.tech
-- Commit a complete family once. On an incomplete family strict mode leaves
-- effects untouched; replay the original single calls including diagnostics.
local function unlock(owner, names)
  if tech.add_recipe_unlocks and tech.add_recipe_unlocks(owner, names, true) then return end
  for _, name in ipairs(names) do tech.add_recipe_unlock(owner, name) end
end
unlock("fluid-handling", { "bob-storage-tank-all-corners", "bob-valve", "bob-overflow-valve", "bob-topup-valve" })

-- 0.17.60 balancing
bobmods.lib.tech.add_recipe_unlock("oil-processing", "bob-oil-processing")
bobmods.lib.tech.remove_science_pack("robotics", "chemical-science-pack")
bobmods.lib.tech.remove_prerequisite("robotics", "advanced-oil-processing")
bobmods.lib.tech.remove_prerequisite("robotics", "chemical-science-pack")
bobmods.lib.tech.remove_science_pack("construction-robotics", "chemical-science-pack")
bobmods.lib.tech.remove_science_pack("logistic-robotics", "chemical-science-pack")
bobmods.lib.tech.remove_science_pack("worker-robots-speed-1", "chemical-science-pack")
bobmods.lib.tech.add_prerequisite("worker-robots-speed-2", "bob-robots-1")
bobmods.lib.tech.add_prerequisite("worker-robots-storage-1", "bob-robots-1")
if not mods["bobequipment"] then
  bobmods.lib.tech.add_prerequisite("personal-roboport-equipment", "chemical-science-pack")
end

-- 2.0 revisions
bobmods.lib.tech.replace_prerequisite("lubricant", "advanced-oil-processing", "oil-processing")
bobmods.lib.tech.remove_science_pack("lubricant", "chemical-science-pack")
bobmods.lib.tech.remove_science_pack("electric-engine", "chemical-science-pack")

bobmods.lib.tech.remove_recipe_unlock("oil-processing", "solid-fuel-from-petroleum-gas")
bobmods.lib.tech.remove_recipe_unlock("advanced-oil-processing", "solid-fuel-from-light-oil")
bobmods.lib.tech.remove_recipe_unlock("advanced-oil-processing", "solid-fuel-from-heavy-oil")
unlock("flammables", { "solid-fuel-from-petroleum-gas", "solid-fuel-from-light-oil", "solid-fuel-from-heavy-oil" })

if bobmods.tech and bobmods.tech.advanced_logistic_science then
  bobmods.lib.tech.replace_science_pack("logistics-4", "production-science-pack", "bob-advanced-logistic-science-pack")
  bobmods.lib.tech.replace_prerequisite("logistics-4", "production-science-pack", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.add_science_pack("logistics-5", "bob-advanced-logistic-science-pack", 1)
  bobmods.lib.tech.add_prerequisite("logistics-5", "production-science-pack")

  bobmods.lib.tech.replace_science_pack(
    "bob-bulk-inserter-2",
    "production-science-pack",
    "bob-advanced-logistic-science-pack"
  )
  bobmods.lib.tech.replace_prerequisite(
    "bob-bulk-inserter-2",
    "production-science-pack",
    "bob-advanced-logistic-science-pack"
  )

  if data.raw.technology["bob-robotics-3"] then
    bobmods.lib.tech.replace_science_pack(
      "bob-robotics-3",
      "utility-science-pack",
      "bob-advanced-logistic-science-pack"
    )
    bobmods.lib.tech.replace_prerequisite(
      "bob-robotics-3",
      "utility-science-pack",
      "bob-advanced-logistic-science-pack"
    )
  end
  if data.raw.technology["bob-robotics-4"] then
    bobmods.lib.tech.replace_science_pack(
      "bob-robotics-4",
      "utility-science-pack",
      "bob-advanced-logistic-science-pack"
    )
    bobmods.lib.tech.remove_prerequisite("bob-robotics-4", "utility-science-pack")
  end

  bobmods.lib.tech.add_science_pack("bob-fluid-handling-4", "bob-advanced-logistic-science-pack", 1)
  bobmods.lib.tech.add_prerequisite("bob-fluid-handling-4", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.add_science_pack("bob-armoured-railway-2", "bob-advanced-logistic-science-pack", 1)
  bobmods.lib.tech.add_prerequisite("bob-armoured-railway-2", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.add_science_pack("bob-armoured-fluid-wagon-2", "bob-advanced-logistic-science-pack", 1)
  bobmods.lib.tech.add_prerequisite("bob-armoured-fluid-wagon-2", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.replace_science_pack("bob-robots-2", "utility-science-pack", "bob-advanced-logistic-science-pack")
  bobmods.lib.tech.replace_prerequisite("bob-robots-2", "utility-science-pack", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.replace_science_pack("bob-robots-3", "utility-science-pack", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.add_science_pack("bob-robots-4", "bob-advanced-logistic-science-pack", 1)
  bobmods.lib.tech.add_prerequisite("bob-robots-4", "utility-science-pack")

  bobmods.lib.tech.replace_science_pack(
    "bob-robo-modular-3",
    "utility-science-pack",
    "bob-advanced-logistic-science-pack"
  )
  bobmods.lib.tech.replace_prerequisite(
    "bob-robo-modular-3",
    "utility-science-pack",
    "bob-advanced-logistic-science-pack"
  )

  bobmods.lib.tech.replace_science_pack(
    "bob-robo-modular-4",
    "utility-science-pack",
    "bob-advanced-logistic-science-pack"
  )
  bobmods.lib.tech.remove_prerequisite("bob-robo-modular-4", "utility-science-pack")

  bobmods.lib.tech.add_science_pack("logistic-system-2", "bob-advanced-logistic-science-pack", 1)
  bobmods.lib.tech.add_science_pack("logistic-system-3", "bob-advanced-logistic-science-pack", 1)

  bobmods.lib.tech.replace_science_pack(
    "inserter-stack-size-bonus-3",
    "production-science-pack",
    "bob-advanced-logistic-science-pack"
  )
  bobmods.lib.tech.replace_prerequisite(
    "inserter-stack-size-bonus-3",
    "production-science-pack",
    "bob-advanced-logistic-science-pack"
  )

  bobmods.lib.tech.replace_science_pack(
    "inserter-stack-size-bonus-4",
    "production-science-pack",
    "bob-advanced-logistic-science-pack"
  )

  bobmods.lib.tech.replace_science_pack(
    "inserter-capacity-bonus-8",
    "production-science-pack",
    "bob-advanced-logistic-science-pack"
  )
  bobmods.lib.tech.replace_prerequisite(
    "inserter-capacity-bonus-8",
    "production-science-pack",
    "bob-advanced-logistic-science-pack"
  )

  bobmods.lib.tech.replace_science_pack("toolbelt-3", "production-science-pack", "bob-advanced-logistic-science-pack")
  bobmods.lib.tech.replace_prerequisite("toolbelt-3", "production-science-pack", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.replace_science_pack("toolbelt-4", "production-science-pack", "bob-advanced-logistic-science-pack")
  bobmods.lib.tech.replace_science_pack("toolbelt-5", "production-science-pack", "bob-advanced-logistic-science-pack")

  bobmods.lib.tech.add_science_pack("bob-infinite-worker-robots-storage-4", "bob-advanced-logistic-science-pack", 1)
  bobmods.lib.tech.add_science_pack(
    "bob-infinite-character-logistic-trash-slots-1",
    "bob-advanced-logistic-science-pack",
    1
  )

  --balance
  --may have been replaced by tech mod
  bobmods.lib.tech.remove_science_pack("inserter-capacity-bonus-4", "bob-advanced-logistic-science-pack")
  bobmods.lib.tech.remove_prerequisite("inserter-capacity-bonus-4", "bob-advanced-logistic-science-pack")

  if data.raw.technology["bob-more-inserters-2"] then
    bobmods.lib.tech.replace_science_pack(
      "bob-more-inserters-2",
      "production-science-pack",
      "bob-advanced-logistic-science-pack"
    )
    bobmods.lib.tech.replace_prerequisite(
      "bob-more-inserters-2",
      "production-science-pack",
      "bob-advanced-logistic-science-pack"
    )
  end
end

--balance
bobmods.lib.tech.remove_science_pack("logistics-3", "production-science-pack")
if settings.startup["bobmods-logistics-beltoverhaul"].value == true then
  bobmods.lib.tech.remove_prerequisite("logistics-3", "lubricant")
end
bobmods.lib.tech.add_prerequisite("logistics-3", "logistics-2")
bobmods.lib.tech.replace_prerequisite("logistics-3", "production-science-pack", "chemical-science-pack")

if data.raw.technology["bob-long-inserters-2"] then
  bobmods.lib.tech.replace_prerequisite("bob-long-inserters-2", "chemical-science-pack", "logistics-3")
end
if data.raw.technology["bob-more-inserters-2"] then
  bobmods.lib.tech.replace_prerequisite("bob-more-inserters-2", "logistics-3", "logistics-4")
end

bobmods.lib.tech.remove_science_pack("inserter-capacity-bonus-4", "production-science-pack")
bobmods.lib.tech.remove_science_pack("logistic-system", "utility-science-pack")
bobmods.lib.tech.replace_prerequisite("logistic-system", "utility-science-pack", "chemical-science-pack")

bobmods.lib.tech.set_science_pack_count("logistic-system", 100)
bobmods.lib.tech.set_science_pack_count("fluid-wagon", 50)

bobmods.lib.tech.remove_recipe_unlock("automation", "long-handed-inserter")

if settings.startup["bobmods-logistics-inserteroverhaul"].value == true then
  bobmods.lib.tech.remove_recipe_unlock("fast-inserter", "fast-inserter")
  bobmods.lib.tech.remove_recipe_unlock("bulk-inserter", "bulk-inserter")

  bobmods.lib.tech.add_recipe_unlock("fast-inserter", "long-handed-inserter")
  bobmods.lib.tech.add_prerequisite("logistics-2", "electronics")

  bobmods.lib.tech.add_recipe_unlock("bulk-inserter", "bob-red-bulk-inserter")

  bobmods.lib.tech.add_recipe_unlock("bob-express-inserter", "fast-inserter")

  bobmods.lib.tech.add_recipe_unlock("bob-turbo-inserter", "bob-turbo-inserter")

  bobmods.lib.tech.add_recipe_unlock("bob-ultimate-inserter", "bob-express-inserter")

  bobmods.lib.tech.add_science_pack("fast-inserter", "logistic-science-pack", 1)
  if bobmods.tech and bobmods.tech.advanced_logistic_science then
    bobmods.lib.tech.replace_science_pack(
      "bob-turbo-inserter",
      "production-science-pack",
      "bob-advanced-logistic-science-pack"
    )
    bobmods.lib.tech.add_science_pack("bob-ultimate-inserter", "bob-advanced-logistic-science-pack", 1)
    bobmods.lib.tech.replace_science_pack(
      "bob-bulk-inserter-3",
      "production-science-pack",
      "bob-advanced-logistic-science-pack"
    )
    bobmods.lib.tech.add_science_pack("bob-bulk-inserter-4", "bob-advanced-logistic-science-pack", 1)
  end
  bobmods.lib.tech.set_science_pack_count("logistics-2", 70)
  bobmods.lib.tech.set_science_pack_count("logistics-3", 150)
  bobmods.lib.tech.set_science_pack_count("logistics-4", 250)
  bobmods.lib.tech.set_science_pack_count("logistics-5", 300)
else
  bobmods.lib.tech.add_recipe_unlock("bob-long-inserters-1", "long-handed-inserter")
  bobmods.lib.tech.set_science_pack_count("logistics-2", 120)
  bobmods.lib.tech.set_science_pack_count("logistics-3", 250)
end

if settings.startup["bobmods-logistics-beltoverhaul"].value == true then
  bobmods.lib.tech.add_prerequisite("logistics", "logistics-0")
  bobmods.lib.tech.add_recipe_unlock("logistics", "transport-belt")
  bobmods.lib.tech.add_prerequisite("logistic-science-pack", "logistics")
end

-- A frame, when present, owns the material gates of the corresponding
-- robot tier. Resolve each independently: another provider may supply a subset.
local function frame_owner(robot, frame)
  if not data.raw.technology[frame] then return robot end
  tech.add_prerequisite(robot, frame)
  return frame
end
local second = frame_owner("bob-robots-1", "bob-robotics-2")
if data.raw.technology["bob-aluminium-processing"] then tech.add_prerequisite(second, "bob-aluminium-processing") end

local third = frame_owner("bob-robots-2", "bob-robotics-3")
tech.add_prerequisite(third, "processing-unit")
if data.raw.technology["bob-titanium-processing"] then tech.add_prerequisite(third, "bob-titanium-processing") end
tech.add_prerequisite("bob-robo-modular-3", "processing-unit")
if data.raw.item["bob-battery-2"] and data.raw.technology["bob-battery-2"] then tech.add_prerequisite(third, "bob-battery-2") end

local fourth = frame_owner("bob-robots-3", "bob-robotics-4")
if data.raw.item["bob-advanced-processing-unit"] then tech.add_prerequisite(fourth, "bob-advanced-processing-unit") end
if data.raw.item["bob-silicon-nitride"] then tech.add_prerequisite(fourth, "bob-ceramics") end
if data.raw.item["bob-battery-3"] and data.raw.technology["bob-battery-3"] then tech.add_prerequisite(fourth, "bob-battery-3") end

bobmods.lib.tech.remove_recipe_unlock("construction-robotics", "roboport")
bobmods.lib.tech.remove_recipe_unlock("logistic-robotics", "roboport")

if settings.startup["bobmods-logistics-robotparts"].value == true then
  local R = require("prototypes.robot-series")
  tech.add_recipe_unlock("robotics", R.brain(1))
  tech.add_recipe_unlock("construction-robotics", R.tool("construction", 1))
  tech.add_recipe_unlock("logistic-robotics", R.tool("logistic", 1))
  for tier = 2, 4 do
    unlock("bob-robots-" .. (tier - 1), { R.brain(tier), R.tool("construction", tier), R.tool("logistic", tier) })
  end
end

local function pipes(owner, metal, ...)
  local name = "bob-" .. metal .. "-pipe"
  unlock(owner, { name, name .. "-to-ground", ... })
end
pipes("steam-power", "copper")
pipes("steel-processing", "steel")
pipes("plastics", "plastic")
if data.raw.technology["bob-alloy-processing"] then pipes("bob-alloy-processing", "bronze") end
if data.raw.technology["bob-aluminium-processing"] then pipes("bob-aluminium-processing", "aluminium") end
if data.raw.technology["bob-brass-processing"] then pipes("bob-brass-processing", "brass", "bob-brass-chest") end
if data.raw.technology["bob-titanium-processing"] then
  pipes("bob-titanium-processing", "titanium", "bob-titanium-chest")
  tech.add_prerequisite("logistic-system-3", "bob-titanium-processing")
end
if data.raw.technology["bob-tungsten-processing"] then
  pipes("bob-tungsten-processing", "tungsten", "bob-copper-tungsten-pipe", "bob-copper-tungsten-pipe-to-ground")
end

local function remove_inserter_stack_size_bonus(technology)
  if data.raw.technology[technology] and data.raw.technology[technology].effects then
    for i, effect in pairs(data.raw.technology[technology].effects) do
      if effect.type == "inserter-stack-size-bonus" then
        table.remove(data.raw.technology[technology].effects, i)
      end
    end
  end
end

remove_inserter_stack_size_bonus("inserter-capacity-bonus-2")
remove_inserter_stack_size_bonus("inserter-capacity-bonus-7")

bobmods.lib.tech.technology_line_icon_constant(
  "inserter-capacity-bonus",
  1,
  7,
  { icon = "__boblogistics__/graphics/icons/technology/green-inserter.png", icon_size = 128 },
  "__core__/graphics/icons/technology/constants/constant-capacity.png"
)

if settings.startup["bobmods-logistics-disableroboports"].value == true then
  bobmods.lib.tech.remove_recipe_unlock("construction-robotics", "roboport")
  bobmods.lib.tech.remove_recipe_unlock("logistic-robotics", "roboport")
  bobmods.lib.tech.remove_recipe_unlock("bob-robo-modular-1", "roboport")
  bobmods.lib.tech.remove_recipe_unlock("bob-robo-modular-2", "bob-roboport-2")
  bobmods.lib.tech.remove_recipe_unlock("bob-robo-modular-3", "bob-roboport-3")
  bobmods.lib.tech.remove_recipe_unlock("bob-robo-modular-4", "bob-roboport-4")
end

-- Chest ballancing.
bobmods.lib.tech.remove_recipe_unlock("construction-robotics", "passive-provider-chest")
bobmods.lib.tech.remove_recipe_unlock("logistic-robotics", "storage-chest")
bobmods.lib.tech.add_prerequisite("logistic-system", "construction-robotics")

if mods["aai-industry"] then
  bobmods.lib.tech.remove_recipe_unlock("steam-power", "bob-copper-pipe")
  bobmods.lib.tech.remove_recipe_unlock("steam-power", "bob-copper-pipe-to-ground")

  pipes("electricity", "copper")
end
