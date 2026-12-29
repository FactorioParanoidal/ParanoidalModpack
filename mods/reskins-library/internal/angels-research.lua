-- The constructor and the exact-tuple highlight lookup must use the same base.
-- Each producer calls apply only under its own Angel's feature trigger.
local art = {
	refining = {
		["advanced-ore-refining"] = "__angelsrefininggraphics__/graphics/technology/ore-sorting.png",
		["ore-crushing"] = "__angelsrefininggraphics__/graphics/technology/mechanical-refining.png",
		["ore-flotation"] = "__angelsrefininggraphics__/graphics/technology/hydro-refining.png",
		["ore-refining"] = "__angelsrefininggraphics__/graphics/technology/thermal-refining.png",
	},
	smelting = {
		metallurgy = "__angelssmeltinggraphics__/graphics/technology/blast-furnace-tech.png",
		["ore-processing-machine"] = "__angelssmeltinggraphics__/graphics/technology/processing-machine-tech.png",
		["pellet-press"] = "__angelssmeltinggraphics__/graphics/technology/pellet-press-tech.png",
		["powder-metallurgy"] = "__angelssmeltinggraphics__/graphics/technology/sintering-oven-tech.png",
		["strand-casting"] = "__angelssmeltinggraphics__/graphics/technology/strand-casting-machine-tech.png",
	},
}

function art.apply(group, entries)
	for _, entry in pairs(entries) do
		local file = art[group][entry.icon_name]
		if file then
			entry.technology_icon_filename = file
			-- A filename normally implies just one layer. Keep masks except on flat Clowns cards.
			entry.technology_icon_layers = entry.technology_icon_layers or 3
		end
	end
end

return art
