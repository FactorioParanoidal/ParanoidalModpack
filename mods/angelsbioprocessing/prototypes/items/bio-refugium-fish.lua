local AF = angelsmods.functions
local species = require("prototypes.fish-families")
local prototypes = {}
local function liquid(name, order, icons, r, g, b)
  local function color() return {r = r / 255, g = g / 255, b = b / 255} end
  prototypes[#prototypes + 1] = {
    type = "fluid", name = name, icons = icons, subgroup = "angels-bio-fish", order = order,
    default_temperature = 0, max_temperature = 0, heat_capacity = "1kJ",
    base_color = color(), flow_color = color(),
  }
end
liquid("angels-liquid-fish-atmosphere", "ba",
  AF.create_liquid_fluid_icon(nil, {{194, 227, 91}, {184, 239, 0}, {156, 207, 0}}), 156, 206, 0)
liquid("angels-liquid-polluted-fish-atmosphere", "bb",
  AF.create_liquid_fluid_icon(nil, {{194, 227, 91}, {241, 50, 238}, {241, 50, 238}}), 241, 50, 238)

-- Keep separate attack/action trees: downstream mods can change the healing
-- of one species without changing other capsules or the base fish.
for i = 2, #species do
  local row = species[i]
  prototypes[#prototypes + 1] = {
    type = "capsule", name = row.item, icon = row.icon, icon_size = row.size,
    capsule_action = {
      type = "use-on-self",
      attack_parameters = {
        type = "projectile", activation_type = "consume", ammo_category = "capsule", cooldown = 30, range = 0,
        ammo_type = {
          target_type = "position",
          action = {
            type = "direct",
            action_delivery = {
              type = "instant",
              target_effects = {type = "damage", damage = {type = "physical", amount = -40}},
            },
          },
        },
      },
    },
    subgroup = "angels-bio-fish", order = "a" .. row.order, stack_size = 100,
  }
end
liquid("angels-liquid-raw-fish-oil", "da",
  AF.create_viscous_liquid_fluid_icon(nil, {{200, 113, 48}, {200, 113, 48}, {241, 155, 57, 0.8}, {241, 155, 57, 0.8}}),
  194, 122, 29)
liquid("angels-liquid-fish-oil", "db",
  AF.create_viscous_liquid_fluid_icon(nil, {{191, 155, 37}, {191, 155, 37}, {244, 191, 15, 0.8}, {244, 191, 15, 0.8}}),
  191, 155, 37)
prototypes[#prototypes + 1] = {
  type = "item", name = "angels-fish-pulp", icon = "__angelsbioprocessinggraphics__/graphics/icons/fish-pulp.png",
  icon_size = 32, subgroup = "angels-bio-fish", order = "dc", stack_size = 200,
}
data:extend(prototypes)
