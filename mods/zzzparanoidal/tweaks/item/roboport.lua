--фикс расположения робоспота для транспорта
if not data.raw["item-subgroup"]["vehicle-misc1"] then return end
for tier = 3, 4 do
	local item = data.raw.item["bob-vehicle-roboport-equipment-" .. tier]
	if item then
		item.subgroup = "vehicle-misc1"
		item.order = "v[vehicle-equipment]-f[roboport-" .. tier .. "]"
	end
end

