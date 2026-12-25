if not (mods["angelsaddons-storage"] and angelsmods.addons.storage.warehouses) then return end

if angelsmods.industries and data.raw["item-group"]["angels-logistics"] then
  for tier = 2, 4 do
    local subgroup = data.raw["item-subgroup"]["angels-warehouses-" .. tier]
    if subgroup then subgroup.group, subgroup.order = "angels-logistics", "ad[chests-warehouse]" end
  end
end

if not angelsmods.addons.storage.icon_scaling then return end
for _, family in ipairs(require("prototypes.warehouse-families")) do
  for tier = 2, 4 do
    local entity = data.raw[family.type][family.names[tier]]
    if entity then
      local spec = table.deepcopy(entity.icon_draw_specification or {})
      spec.scale, spec.scale_for_many = 3.5, 3.5
      entity.icon_draw_specification = spec
    end
  end
end
