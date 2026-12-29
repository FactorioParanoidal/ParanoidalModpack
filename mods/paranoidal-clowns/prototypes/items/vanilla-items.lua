local AF = angelsmods.functions
local icons = "__paranoidal-clowns__/graphics/icons/"

-- Keep material names and the incoming files separate: the pack matches
-- some of these icons before replacing them, and Reskins is optional.
local function item(name, subgroup, order, file)
  return {
    type = "item", name = "clowns-" .. name, subgroup = subgroup, order = order,
    icon = icons .. (file or name) .. ".png", icon_size = 32, stack_size = 200,
  }
end

local function liquid(name, layers, base, flow)
  return {
    type = "fluid", name = "clowns-" .. name, icons = layers,
    default_temperature = 25, max_temperature = 100, heat_capacity = "0.1kJ",
    base_color = base, flow_color = flow,
  }
end

local depleted, magnesium, osmium = "clowns-depleted-uranium", "clowns-magnesium", "clowns-osmium"
data:extend({
  item("catalyst-metal-violet", "angels-petrochem-catalysts", "f"),

  item("processed-depleted-uranium", depleted, "a"),
  item("pellet-depleted-uranium", depleted, "b"),
  item("powder-depleted-uranium", depleted, "c"),
  item("casting-powder-depleted-uranium", depleted, "d", "powder-depleted-uranium-mix"),
  item("plate-depleted-uranium", depleted .. "-casting", "e"),

  item("phosphorus-ore", "clowns-phosphorus", "a"),
  item("solid-white-phosphorus", "clowns-phosphorus", "b"),
  liquid("liquid-phosphoric-acid", AF.create_liquid_fluid_icon({icons .. "phosphoric-acid.png", 512},
    {{r = 244, g = 125, b = 1}, {242, 242, 242}, {214, 12, 12}}),
    {r = 0.957, g = 0.49, b = 0}, {r = 0.957, g = 0.49, b = 0}),
  liquid("liquid-mercury", AF.create_viscous_liquid_fluid_icon(
    {icon = icons .. "Numbers/Hg.png", icon_size = 32, icon_mipmaps = 2},
    {{184, 184, 208}, {184, 184, 208}, {184, 184, 208}}),
    {184, 184, 208}, {r = 0.8, g = 0.8, b = 0}),
  liquid("liquid-dimethylmercury", AF.create_viscous_liquid_fluid_icon(nil,
    {{118, 141, 138}, {94, 113, 110}, {94, 113, 110}}),
    {118, 141, 138}, {r = 0.1, g = 0.8, b = 0.7}),

  item("magnesium-ore", magnesium, "a"),
  item("processed-magnesium", magnesium, "b"),
  item("pellet-magnesium", magnesium, "c"),
  item("ingot-magnesium", magnesium, "c"),
  {
    type = "fluid", name = "clowns-liquid-molten-magnesium",
    icon = icons .. "molten-magnesium.png", icon_size = 32,
    default_temperature = 650, max_temperature = 650, heat_capacity = "0kJ", auto_barrel = false,
    base_color = {r = 242 / 255, g = 212 / 255, b = 194 / 255},
    flow_color = {r = 242 / 255, g = 212 / 255, b = 194 / 255},
  },
  item("plate-magnesium", magnesium .. "-casting", "f"),

  item("osmium-ore", osmium, "a"),
  item("processed-osmium", osmium, "b"),
  item("pellet-osmium", osmium, "c"),
  item("powder-osmium", osmium, "d"),
  item("casting-powder-osmium", osmium, "e", "powder-osmium"),
  item("plate-osmium", osmium .. "-casting", "f"),

  item("solid-uranium-hexafluoride", "clowns-uranium", "e"),
  item("solid-uranium-tetrafluoride", "clowns-uranium", "d"),
  item("solid-uranium-oxide", "clowns-uranium", "c"),
  item("solid-ammonium-diuranate", "clowns-uranium", "b"),
  item("solid-uranyl-nitrate", "clowns-uranium", "a"),
  liquid("gas-fluorine", AF.create_gas_fluid_icon({icons .. "fluorine.png", 216}, "FFF"),
    {r = 0.71, g = 0.816, b = 0}, {r = 0.71, g = 0.816, b = 0}),
})

-- The ammo donor may expose a single action or an array. Keep inherited
-- effects and picture variants; they are not owned by the new materials.
local magazine = table.deepcopy(data.raw.ammo["uranium-rounds-magazine"])
magazine.name = "clowns-osmium-rounds-magazine"
local action = magazine.ammo_type.action
local physical = {amount = 20, type = "physical"}
local explosion = {type = "damage", damage = {amount = 6, type = "explosion"}}
if action and action.action_delivery then
  local effects = action.action_delivery.target_effects
  effects[2].damage = physical
  effects[3] = explosion
else
  table.insert(action, {action_delivery = {target_effects = {{damage = physical}, explosion}}})
end
local picture = icons .. "osmium-rounds-magazine.png"
magazine.order = "a[basic-clips]-d[osmium-rounds-magazine]"
magazine.icon = nil
magazine.icons = {{icon = picture, icon_size = 64, icon_mipmaps = 4}}
if magazine.pictures then
  magazine.pictures.layers[1].filename = picture
else
  magazine.pictures = {layers = {}}
end
data:extend({magazine})
