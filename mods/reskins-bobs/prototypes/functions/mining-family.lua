-- Copyright (c) 2024 Kirazy. See LICENSE.md.
-- Common to Bob's drills, pumpjacks and the alternative drill skins.
local lib = reskins.lib
local mining = {}

-- Fit animation speed to the installed members, not to the nominal top tier.
-- A one-speed family keeps its actual speed; never divide a duration by zero.
function mining.each(tiers, low, high, paint)
	local drills = data.raw["mining-drill"]
	local slowest, fastest = math.huge, -math.huge
	for name in pairs(tiers) do
		local drill = drills[name]
		if drill then
			slowest = math.min(slowest, drill.mining_speed)
			fastest = math.max(fastest, drill.mining_speed)
		end
	end
	for name, map in pairs(tiers) do
		local drill = drills[name]
		if drill then
			local speed = drill.mining_speed
			if fastest > slowest then
				speed = low + (high - low) * ((speed - slowest) / (fastest - slowest))
			elseif speed <= 0 then
				speed = low
			end
			local tier = lib.tiers.get_tier(map)
			paint(drill, map, tier, lib.tiers.get_tint(tier), speed)
		end
	end
end

local tiers = { ["electric-mining-drill"] = { tier = 1, prog_tier = 1 } }
for i = 1, 4 do tiers["bob-mining-drill-" .. i] = { tier = i + 1, prog_tier = i + 1 } end
for i = 1, 4 do tiers["bob-area-mining-drill-" .. i] = { tier = i, prog_tier = i + 1, area = true } end

function mining.drills(group, paint)
	if reskins.compatibility then reskins.compatibility.triggers.minimachines.miners = true end
	local classic = group == "classic-mining-drill"
	local bob = group == "mining"
	mining.each(tiers, classic and 0.5 or 0.4, classic and 2 or 1.2, function(entity, map, tier, tint, speed)
		local inputs = {
			type = "mining-drill", icon_name = "electric-mining-drill", base_entity_name = "electric-mining-drill",
			mod = bob and "bobs" or "compatibility", group = group, particles = { ["medium-long"] = 3 },
			make_remnants = not classic, tint = tint,
			icon_base = map.area and "large-area-electric-mining-drill" or "electric-mining-drill",
			defer_to_data_updates = bob and entity.name == "electric-mining-drill", -- AAI Industry
		}
		if map.area then inputs.icon_extras = lib.icons.get_symbol("area-drill", tint) end
		lib.setup_standard_entity(entity.name, tier, inputs)
		paint(entity, map.area, tint, speed)
	end)
end

-- All coordinates in the compact sheet tables are pixels before by_pixel.
function mining.layer(stem, rect, speed)
	return {
		filename = stem .. ".png", priority = "high", width = rect[1], height = rect[2],
		shift = util.by_pixel(rect[3], rect[4]), scale = 0.5, animation_speed = speed,
	}
end

return mining
