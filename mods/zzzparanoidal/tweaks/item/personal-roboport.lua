if not (mods.bobequipment and data.raw["item-subgroup"].misc1) then return end
for tier = 3, 4 do
	local item = data.raw.item["bob-personal-roboport-mk" .. tier .. "-equipment"]
	if item then item.subgroup = "misc1" end
end

