-- Pack compatibility belongs here; upstream mod files retain their original definitions.

local pipes = data.raw["heat-pipe"]
if pipes["bob-heat-pipe-4"] then
	pipes["bob-heat-pipe-4"].next_upgrade = nil
end

local projectile = data.raw["artillery-projectile"]["bob-atomic-artillery-projectile"]
if projectile then
	projectile.picture.width = 20
	projectile.picture.height = 60
	projectile.picture.scale = 0.5
end

-- FactorySearch can already have copied the data-stage label. Rebind the
-- corpse to its unit's final label without scanning unrelated enemy families.
if mods["mferrari_lib"] then
	local units = data.raw.unit
	for name, corpse in pairs(data.raw["character-corpse"]) do
		local owner = name:match("^(.*)%-corpse$")
		local unit = owner and units[owner]
		if unit and unit.corpse == name and unit.icon == "__mferrari_lib__/graphics/icon/fake_human.png" then
			corpse.localised_name = {"entity-name.mf-fake-human-corpse", unit.localised_name or {"entity-name." .. unit.name}}
		end
	end
end
