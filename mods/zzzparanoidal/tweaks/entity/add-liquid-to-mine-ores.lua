-- Mining fluid rules from KaoExtended and the Beta 8 Angel schedule. Some
-- cores share their parent's mining table. Do not change their products or
-- apply a core's fluid requirement to the normal deposit (or vice versa).
local resources, fluids = data.raw.resource, data.raw.fluid
local function set_mining(name, fluid, amount, time)
	local ore = resources[name]
	if not (ore and ore.minable) or (fluid and not fluids[fluid]) then return end
	local mining = {}
	for key, value in pairs(ore.minable) do mining[key] = value end
	mining.required_fluid, mining.fluid_amount = fluid, amount
	if time then mining.mining_time = time end
	ore.minable = mining
end
local function group(names, fluid, amount)
	for _, name in ipairs(names) do set_mining(name, fluid, amount) end
end
-- bob-sort-gem-ore is a recipe, not a second deposit. Leave the DLC's
-- identically named tungsten deposit to the Vulcanus mining rules.
if not mods["space-age"] then set_mining("tungsten-ore", "water", 20) end
group({"iron-ore", "bob-zinc-ore", "bob-tin-ore", "bob-quartz", "bob-lead-ore",
	resources["bob-rutile-ore"] and "bob-rutile-ore" or "rutile",
	resources["bob-bauxite-ore"] and "bob-bauxite-ore" or "bauxite"}, "water", 20)
group({"copper-ore", "stone", "bob-sulfur", "bob-silver-ore", "bob-nickel-ore", "bob-gold-ore", "bob-gem-ore"}, "steam", 20)
set_mining("bob-cobalt-ore", "water", 20)

-- Index by the actual ore number even if some of the six are absent.
local schedules = {
	{"water", "sulfuric-acid", 7}, {"steam", "angels-liquid-hydrofluoric-acid", 14},
	{"water", "sulfuric-acid", 7}, {"steam", "angels-liquid-hydrochloric-acid", 12},
	{"steam", "angels-liquid-nitric-acid", 10}, {"steam", "angels-liquid-nitric-acid", 10},
}
for index, spec in ipairs(schedules) do
	set_mining("angels-ore" .. index, spec[1], 100)
	set_mining("infinite-angels-ore" .. index, spec[2], 100, spec[3])
end
set_mining("infinite-coal", nil, nil)
