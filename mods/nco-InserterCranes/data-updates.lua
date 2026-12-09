--log("data-updates")
local make_crane_entity = require("data.entity")
local make_crane_item = require("data.item")
local make_crane_recipe = require("data.recipe")
local setup_crane_tech = require("data.tech")

local function register_crane(entityName, newName, wide, forced_ips)
	make_crane_entity(entityName, newName, wide, forced_ips)
	make_crane_item(entityName, newName, wide)
	make_crane_recipe(entityName, newName, wide)
	setup_crane_tech(entityName, newName)
end

-- With Bob's Logistics the eight-crane profile needs all four colour bases.
-- Check actual prototypes, not a setting: another provider may supply them.
if mods["boblogistics"] then
	local missing = {}
	for _, name in ipairs({"bulk-inserter", "bob-red-bulk-inserter", "bob-turbo-bulk-inserter", "bob-express-bulk-inserter"}) do
		for _, kind in ipairs({"inserter", "item", "recipe"}) do
			if not data.raw[kind][name] then missing[#missing + 1] = kind .. "/" .. name end
		end
	end
	if #missing > 0 then
		error("nco-InserterCranes: the eight Bob cranes require four complete bulk inserter tiers. " ..
			"Use the Bob inserter overhaul (bobmods-logistics-inserteroverhaul) or a compatible provider. Missing: " .. table.concat(missing, ", "), 0)
	end
end

--vanilla inserters
local speed_limit = 108
local speed_limit_wide = 324
if mods["bobinserters"] then
	--if we can set dropoff points 2 row train station become possible for every inserter
	speed_limit = nil
	speed_limit_wide = nil
end

register_crane("bulk-inserter", "nco-wide-crane", true, speed_limit_wide)
register_crane("bulk-inserter", "nco-crane", false, speed_limit)

-- bob's logistics
if mods["boblogistics"] then
	register_crane("bob-red-bulk-inserter", "nco-red-wide-crane", true, nil)
	register_crane("bob-red-bulk-inserter", "nco-red-crane", false, nil)

	register_crane("bob-turbo-bulk-inserter", "nco-wide-turbo-crane", true, nil)
	register_crane("bob-turbo-bulk-inserter", "nco-turbo-crane", false, nil)

	register_crane("bob-express-bulk-inserter", "nco-wide-express-crane", true, nil)
	register_crane("bob-express-bulk-inserter", "nco-express-crane", false, nil)
end

--krastorio 2
if mods["Krastorio2"] then
	--wide (6x2)
	register_crane("kr-superior-inserter", "nco-superior-wide-crane", true, nil)
	--normal (2x2)
	register_crane("kr-superior-inserter", "nco-superior-crane", false, nil)
end
