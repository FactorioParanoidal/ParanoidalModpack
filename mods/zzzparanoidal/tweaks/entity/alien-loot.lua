-- bob enemies
-- unitName = prefix + tier + element + type
local prefix = "bob-"
local enemyTiers = { "small-", "medium-", "big-", "huge-", "titan-", "behemoth-", "leviathan-" }
local elements = { "poison-", "piercing-", "fire-", "explosive-", "electric-" }
local enemyTypes = { "biter", "spitter" }
local elementToColor = {
	["poison-"] = { "-green" },
	["piercing-"] = { "", "-yellow" },
	["fire-"] = { "-red" },
	["explosive-"] = { "-orange" },
	["electric-"] = { "-blue", "-purple" },
}

local drops = settings.startup["bobmods-enemies-aliensdropartifacts"]
if data.raw.item["bob-small-alien-artifact"] and (not drops or drops.value) then
	-- bob enemies loot
	for tier, tierName in ipairs(enemyTiers) do
		for _, element in ipairs(elements) do
			for _, enemyType in ipairs(enemyTypes) do
				local enemyFullName = prefix .. tierName .. element .. enemyType
				local unit = data.raw.unit[enemyFullName]
				if unit then
					local probability = (tier * tier) / 100
					for _, color in ipairs(elementToColor[element]) do
						local artifact = "bob-small-alien-artifact" .. color
						if data.raw.item[artifact] then
							unit.loot = unit.loot or {}
							table.insert(unit.loot, {
								type = "item", name = artifact, amount_min = 0, amount_max = 3,
								independent_probability = probability,
							})
						end
					end
				end
			end
		end
	end
	-- common enemy loot
	table.insert(
		data.raw.unit["small-biter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 1, independent_probability = 0.01 }
	) --DrD all enemy count_min
	table.insert(
		data.raw.unit["small-spitter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 1, independent_probability = 0.01 }
	)
	table.insert(
		data.raw.unit["medium-biter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 3, independent_probability = 0.01 }
	)
	table.insert(
		data.raw.unit["medium-spitter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 3, independent_probability = 0.01 }
	)
	table.insert(
		data.raw.unit["big-biter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 4, independent_probability = 0.01 }
	)
	table.insert(
		data.raw.unit["big-spitter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 4, independent_probability = 0.01 }
	)

	table.insert(
		data.raw.unit["behemoth-biter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 12, independent_probability = 0.01 }
	)
	table.insert(
		data.raw.unit["behemoth-spitter"].loot,
		{ type = "item", name = "bob-small-alien-artifact", amount_min = 0, amount_max = 12, independent_probability = 0.01 }
	)
end

