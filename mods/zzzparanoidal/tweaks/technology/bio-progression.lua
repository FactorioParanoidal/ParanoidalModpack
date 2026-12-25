-- After material and bio unlocks are assembled, before gem consumer prerequisites are derived.
local raw, tech = data.raw, bobmods.lib.tech
local technologies, recipes = raw.technology, raw.recipe
local bio2, bio3, paste = "angels-bio-processing-alien-2", "angels-bio-processing-alien-3", "angels-bio-processing-paste"
local slag, chemical, production = "angels-slag-processing-2", "chemical-science-pack", "production-science-pack"
local gems = "paranoidal-late-gem-processing"
local graphics = "__angelsbioprocessinggraphics__/graphics/"
local moves, grants = {}, {}
local finite = require("tweaks.technology.finite-research")
local function active(technology)
	return technology and not technology.hidden and technology.enabled ~= false and technology.max_level ~= "infinite"
end
-- All moves are applied together below. Index each participating owner only
-- once, before creating any split research or moving a grant.
local function opens(owner, name)
	local recipe, technology = recipes[name], technologies[owner]
	if not recipe or recipe.hidden or not active(technology) then return false end
	local found = grants[owner]
	if not found then
		found = {}
		for _, effect in ipairs(technology.effects or {}) do
			if effect.type == "unlock-recipe" and effect.recipe then found[effect.recipe] = true end
		end
		grants[owner] = found
	end
	return found[name]
end

local function research(name, icon, size, order, parents, count, time, later)
	local packs = { { "automation-science-pack", 1 }, { "logistic-science-pack", 1 }, { chemical, 1 } }
	if later then packs[#packs + 1] = { production, 1 } end
	local unit = {count = count, time = time, ingredients = packs}
	if technologies[name] or not finite.available(name, parents, unit) then return false end
	data:extend({ {
		type = "technology", name = name, icon = graphics .. icon .. ".png", icon_size = size, order = order,
		prerequisites = parents, unit = unit, effects = {},
	} })
	return true
end

local enhancer = "paranoidal-crystal-enhancement"
if opens(bio2, "angels-crystal-enhancer") and opens(slag, "angels-catalysator-green")
	and research(enhancer, "icons/crystal-enhancer", 32, "c-a", { bio2, slag }, 50, 30) then
	moves[#moves + 1] = { "angels-crystal-enhancer", { enhancer } }
	if opens("angels-bio-processing-crystal-shard-2", "angels-crystal-shard-crystalization-2") then
		tech.add_prerequisite("angels-bio-processing-crystal-shard-2", enhancer)
	end
end

local colours = {
	-- Colour, paste metal, first powder, metallurgical research, needs a late cut stone.
	{ "green", "zinc", "angels-powder-zinc", "angels-zinc-smelting-2", true },
	{ "blue", "cobalt", "angels-powder-cobalt", "angels-cobalt-smelting-2", false },
	{ "yellow", "gold", "angels-powder-gold", "angels-gold-smelting-2", true },
	{ "purple", "titanium", "angels-powder-titanium", "angels-titanium-smelting-2", true },
	{ "orange", "tungsten", "angels-powder-tungsten", "angels-tungsten-smelting-1", true },
}
local split = false
for index, row in ipairs(colours) do
	local colour, metal, powder, source, late_gem = table.unpack(row)
	local base = "angels-paste-" .. metal
	local precursor = "angels-alien-pre-artifact-" .. colour
	local small = "angels-small-alien-artifact-" .. colour
	if opens(paste, base) and opens(source, powder) and opens(bio3, precursor) and opens(bio3, small)
		and (not late_gem or active(technologies[gems])) then
		local name = "paranoidal-bio-artifacts-" .. colour
		local prerequisites = { bio3, source }
		if late_gem then prerequisites[#prerequisites + 1] = gems end
		if research(name, "icons/paste-" .. metal, 32, "c-a-" .. index, prerequisites, 30, 15, metal ~= "zinc") then
			for _, recipe in ipairs({base, precursor, small}) do
				moves[#moves + 1] = {recipe, {name}}
			end
			split = true
		end
	end
end

if split then
	-- Removing late colours no longer holds the core research behind late gems. Keep its blue tier explicit.
	tech.add_prerequisite(bio3, chemical)
	tech.add_new_science_pack(bio3, chemical, 1)
	if opens(bio3, "angels-alien-pre-artifact-base") and opens("angels-iron-smelting-2", "angels-powder-iron") then
		tech.add_prerequisite(bio3, "angels-iron-smelting-2")
	end
	if opens(bio3, "angels-alien-pre-artifact-red") and opens("angels-copper-smelting-2", "angels-powder-copper") then
		tech.add_prerequisite(bio3, "angels-copper-smelting-2")
	end
end
require("tweaks.technology.unlock-batch").apply(moves, true)
