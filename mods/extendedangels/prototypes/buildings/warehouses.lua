if not (mods["angelsaddons-storage"] and angelsmods.addons.storage.warehouses) then return end

local tint = angelsmods.addons.storage.number_tint
for _, family in ipairs(require("prototypes.warehouse-families")) do
  local entity = data.raw[family.type][family.name]
  local item = data.raw.item[family.name]
  if entity and item then
    entity.inventory_size = family.sizes[1]
    for tier = 2, 4 do
      local name = family.names[tier]
      local order_id = name == "angels-warehouse-mk3" and "warehouse-mk3" or name
      extangels.extend_building(name, {
        source = family.name, type = family.type, tier = tier, icon = family.icon,
        order = family.order .. "[" .. order_id .. "]", subgroup = "angels-warehouses-" .. tier,
        inventory_size = family.sizes[tier], next_upgrade = family.names[tier + 1],
      }, tint)
    end
    item.icons = extangels.numeral_tier({ icon = family.icon, icon_size = 32 }, 1, tint)
    entity.icons = table.deepcopy(item.icons)
  end
end
