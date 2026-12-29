-- Each pair is published at its original data-stage boundary. Keep optional
-- Assembly categories and material substitutions in data-updates.
local icons = "__bobelectronics__/graphics/icons/"
local function item(name, amount) return { type = "item", name = name, amount = amount } end
local function fluid(name, amount) return { type = "fluid", name = name, amount = amount } end

local function register(name, product, recipe, yield, ...)
  product.type, product.name, product.stack_size = "item", name, 200
  product.icon = icons .. product.icon .. ".png"
  recipe.type, recipe.name, recipe.enabled = "recipe", name, false
  recipe.results = { item(name, yield) }
  data:extend({ product, recipe, ... })
end

local function sound(id, volume, speed)
  return { filename = "__base__/sound/item/" .. id .. ".ogg", volume = volume, speed = speed }
end
local wire_move = sound("wire-inventory-move", 0.8)
local wire_pick = sound("wire-inventory-pickup", 0.6)
local circuit_move = sound("electric-small-inventory-move", 1)
local circuit_pick = sound("electric-small-inventory-pickup", 0.7)

local function part(name, product, recipe, yield)
  product.subgroup = "bob-electronic-components"
  product.drop_sound, product.inventory_move_sound, product.pick_sound = wire_move, wire_move, wire_pick
  recipe.allow_decomposition, recipe.allow_productivity = false, true
  register(name, product, recipe, yield)
end

if data.raw.item["bob-tin-plate"] then
  part("bob-tinned-copper-cable", {
    icon = "tinned-copper-cable", order = "0-a1[bob-tinned-copper-cable]", weight = 312.5,
  }, {
    categories = { "crafting" }, ingredients = { item("copper-cable", 3), item("bob-tin-plate", 1) },
  }, 3)
end
part("bob-insulated-cable", {
  icon = "insulated-cable", order = "0-a2[bob-insulated-cable]", weight = 500,
}, {
  categories = { "crafting" }, ingredients = { item("copper-cable", 2), item("bob-rubber", 1) },
}, 2)
if data.raw.item["bob-gold-plate"] then
  part("bob-gilded-copper-cable", {
    icon = "gilded-copper-cable", order = "0-a3[bob-gilded-copper-cable]", weight = 500,
  }, {
    categories = { "advanced-crafting" }, ingredients = { item("copper-cable", 3), item("bob-gold-plate", 1) },
  }, 3)
end
if data.raw.item["bob-solder-alloy"] then
  part("bob-solder", {
    icon = "solder", icon_size = 64, order = "0-a4[solder]", weight = 1000,
  }, {
    categories = { "crafting" }, energy_required = 2, auto_recycle = false,
    ingredients = { item("bob-solder-alloy", 4), item("bob-resin", 1) },
  }, 5)
end

part("bob-basic-electronic-components", {
  icon = "basic-electronic-components", icon_size = 128, order = "0-b1[basic-electronic-components]", weight = 250,
}, {
  categories = { "advanced-crafting" }, energy_required = 2,
  ingredients = { item("copper-cable", 2), item("coal", 1) },
}, 5)
part("bob-electronic-components", {
  icon = "electronic-components", icon_size = 128, order = "0-b2[electronic-components]", weight = 250,
}, {
  categories = { "advanced-crafting" }, energy_required = 3.5,
  ingredients = { item("copper-cable", 3), item("plastic-bar", 1) },
}, 5)
part("bob-integrated-electronics", {
  icon = "integrated-electronics", icon_size = 128, order = "0-b3[integrated-electronics]", weight = 250,
}, {
  categories = { "crafting-with-fluid" }, energy_required = 5,
  ingredients = { item("copper-cable", 4), item("plastic-bar", 1), fluid("sulfuric-acid", 5) },
}, 5)
part("bob-processing-electronics", {
  icon = "cpu", icon_size = 128, order = "0-b4[cpu]", weight = 500,
}, {
  categories = { "crafting-with-fluid" }, energy_required = 7,
  ingredients = { item("copper-cable", 5), item("plastic-bar", 1), fluid("sulfuric-acid", 10) },
}, 5)

-- Unlike the components, boards have independent sound definitions (even
-- move and drop). The substrate sets the pitch, not the finished board tier.
local wood = { move = 0.7, pick = 0.8 }
local phenolic = { move = 0.7, pick = 0.8, speed = 0.85 }
local fibreglass = { move = 0.85, pick = 0.85, speed = 1.6 }
local function board(icon, order, weight, material)
  return {
    icon = icon, icon_size = 64, order = order .. "[" .. icon .. "]", weight = weight,
    subgroup = "bob-boards",
    drop_sound = sound("wood-inventory-move", material.move, material.speed),
    inventory_move_sound = sound("wood-inventory-move", material.move, material.speed),
    pick_sound = sound("wood-inventory-pickup", material.pick, material.speed),
  }
end

register("bob-wooden-board", board("wooden-board", "c-a1", 250, wood), {
  categories = { "crafting" }, auto_recycle = false, allow_productivity = true,
  ingredients = { item("wood", 1) },
}, 2)
register("bob-phenolic-board", board("phenolic-board", "c-a2", 250, phenolic), {
  categories = { "advanced-crafting" }, auto_recycle = false, allow_productivity = true,
  ingredients = { item("wood", 1), item("bob-resin", 1) },
}, 2)
register("bob-fibreglass-board", board("fibreglass-board", "c-a3", 250, fibreglass), {
  categories = { "advanced-crafting" }, auto_recycle = false, allow_productivity = true,
  ingredients = { item("plastic-bar", 1) },
}, 2)

local basic = board("basic-circuit-board", "c-b1", 500, wood)
basic.subgroup = "bob-electronic-boards"
register("bob-basic-circuit-board", basic, {
  categories = { "crafting" }, energy_required = 1, allow_decomposition = false,
  ingredients = { item("bob-wooden-board", 1), item("copper-cable", 3) },
}, 1)
local function etched(id, order, weight, substrate, copper, etchant, time)
  local material = substrate == "bob-phenolic-board" and phenolic or fibreglass
  register("bob-" .. id, board(id, order, weight, material), {
    categories = { "crafting-with-fluid" }, energy_required = time,
    allow_decomposition = false, allow_productivity = true,
    ingredients = { item(substrate, 1), item("copper-plate", copper), fluid("bob-ferric-chloride-solution", etchant) },
  }, 1)
end
etched("circuit-board", "c-b2", 1000, "bob-phenolic-board", 1, 5, 5)
etched("superior-circuit-board", "c-b3", 1000, "bob-fibreglass-board", 1, 5, 10)
etched("multi-layer-circuit-board", "c-b4", 2500, "bob-fibreglass-board", 2, 10, 15)

local function circuit(name, product, recipe, ...)
  product.icon_size, product.subgroup = 64, "bob-electronic-boards"
  product.drop_sound, product.inventory_move_sound, product.pick_sound = circuit_move, circuit_move, circuit_pick
  recipe.allow_decomposition = false
  register(name, product, recipe, 1, ...)
end
circuit("electronic-circuit", {
  icon = "basic-electronic-circuit-board", order = "c-c1[electronic-circuit]", weight = 1000,
}, {
  categories = { "crafting" }, energy_required = 1,
  ingredients = { item("bob-wooden-board", 1), item("bob-basic-electronic-components", 4) },
})
circuit("advanced-circuit", {
  icon = "electronic-circuit-board", order = "c-c2[advanced-circuit]", weight = 1000,
}, {
  categories = { "crafting" }, energy_required = 5,
  ingredients = { item("bob-circuit-board", 1), item("bob-basic-electronic-components", 4), item("bob-electronic-components", 4) },
})
circuit("processing-unit", {
  icon = "electronic-logic-board", order = "c-c3[electronic-logic-board]", weight = 1000,
}, {
  categories = { "advanced-crafting" }, energy_required = 10,
  ingredients = {
    item("bob-superior-circuit-board", 1), item("bob-basic-electronic-components", 4),
    item("bob-electronic-components", 8), item("bob-integrated-electronics", 6),
  },
})

local function achievement(tier, amount, order)
  local name = "bob-computer-age-" .. tier
  return {
    type = "produce-per-hour-achievement", name = name,
    icon = "__boblibrary__/graphics/icons/achievement/" .. name .. ".png", icon_size = 128,
    item_product = "bob-advanced-processing-unit", amount = amount,
    order = "d[production]-e[advanced-processing-unit-production]-" .. order,
  }
end
circuit("bob-advanced-processing-unit", {
  icon = "electronic-processing-board", order = "c-c4[bob-advanced-processing-unit]", weight = 2500,
}, {
  categories = { "advanced-crafting" }, energy_required = 15,
  ingredients = {
    item("bob-multi-layer-circuit-board", 1), item("bob-basic-electronic-components", 6),
    item("bob-electronic-components", 6), item("bob-integrated-electronics", 8), item("bob-processing-electronics", 4),
  },
}, achievement(1, 1000, "a"), achievement(2, 3000, "b"), achievement(3, 10000, "c"))

-- Base achievements count a different product and retain different thresholds.
local achievements = data.raw["produce-per-hour-achievement"]
achievements["computer-age-1"].amount = 1000
achievements["computer-age-2"].amount = 5000
achievements["computer-age-3"].amount = 15000
