-- Keep the original donors: the added ports and pass-through patches in the
-- pack rely on these exact machine layouts, not an arbitrary previous tier.
local icons = "__angelsrefininggraphics__/graphics/icons/"
local tint = angelsmods.refining.number_tint

extangels.extend_building("angels-hydro-plant-4", {
  source = "angels-hydro-plant", tier = 4, icon = icons .. "hydro-plant.png", icon_size = 64,
  subgroup = "angels-water-treatment-building", order = "a[hydro-plant]-d[mk4]",
  module_slots = 4, crafting_speed = 4, emissions_per_minute = 0.06 * 60, energy_usage = "300kW",
}, tint)
extangels.extend_building("angels-salination-plant-3", {
  source = "angels-salination-plant", tier = 3, icon = icons .. "salination-plant.png", icon_size = 64,
  subgroup = "angels-water-treatment-building", order = "f[salination-plant3]",
  module_slots = 3, crafting_speed = 3, emissions_per_minute = 0.05 * 60, energy_usage = "300kW",
}, tint)
extangels.extend_building("angels-washing-plant-3", {
  source = "angels-washing-plant", tier = 3, icon = icons .. "washing-plant-ico.png",
  subgroup = "angels-washing-building", order = "b[washing-plant]-c[mk3]",
  next_upgrade = "angels-washing-plant-4",
  module_slots = 3, crafting_speed = 3, emissions_per_minute = 0.05 * 60, energy_usage = "200kW",
}, tint)
extangels.extend_building("angels-washing-plant-4", {
  source = "angels-washing-plant", tier = 4, icon = icons .. "washing-plant-ico.png",
  subgroup = "angels-washing-building", order = "b[washing-plant]-d[mk4]",
  module_slots = 4, crafting_speed = 4, emissions_per_minute = 0.06 * 60, energy_usage = "250kW",
}, tint)
extangels.extend_building("angels-ore-crusher-4", {
  source = "angels-ore-crusher-3", tier = 4, icon = icons .. "ore-crusher.png", icon_size = 64,
  subgroup = "angels-ore-crusher", order = "e[ore-crusher-4]",
  module_slots = 4, crafting_speed = 4, emissions_per_minute = 0.06 * 60, energy_usage = "175kW",
}, tint)
extangels.extend_building("angels-ore-floatation-cell-4", {
  source = "angels-ore-floatation-cell-3", tier = 4, icon = icons .. "ore-floatation-cell.png", icon_size = 64,
  subgroup = "angels-ore-floatation", order = "d[ore-floatation-cell-4]",
  module_slots = 4, crafting_speed = 2, emissions_per_minute = 0.05 * 60, energy_usage = "350kW",
}, tint)
extangels.extend_building("angels-ore-leaching-plant-4", {
  source = "angels-ore-leaching-plant-3", tier = 4, icon = "__extendedangels__/graphics/icons/ore-leaching-plant-4.png",
  subgroup = "angels-ore-leaching", order = "d[ore-leaching-plant-4]",
  module_slots = 4, crafting_speed = 2, emissions_per_minute = 0.07 * 60, energy_usage = "350kW",
}, tint)
extangels.extend_building("angels-ore-refinery-3", {
  source = "angels-ore-refinery-2", tier = 3, icon = icons .. "ore-refinery.png", icon_size = 64,
  subgroup = "angels-ore-refining", order = "c[ore-refinery-3]",
  module_slots = 3, crafting_speed = 2, emissions_per_minute = 0.04 * 60, energy_usage = "400kW",
}, tint)

for name, order in pairs({
  ["angels-hydro-plant"] = "a[hydro-plant]-a[mk1]",
  ["angels-hydro-plant-2"] = "a[hydro-plant]-b[mk2]",
  ["angels-hydro-plant-3"] = "a[hydro-plant]-c[mk3]",
  ["angels-washing-plant"] = "b[washing-plant]-a[mk1]",
  ["angels-washing-plant-2"] = "b[washing-plant]-b[mk2]",
}) do
  if data.raw.item[name] then data.raw.item[name].order = order end
end
