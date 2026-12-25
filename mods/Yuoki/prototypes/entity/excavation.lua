-- Both tiers use the same footprint and pipe layout. Build fresh tables for each machine.
local M = {}
local function machine(name, icon, health, edge, category, power, pollution, master)
	return {
		type = "assembling-machine", name = name, icon_size = 64, icon = "__Yuoki__/graphics/" .. icon,
		flags = { "placeable-neutral", "player-creation" }, minable = { mining_time = 0.5, result = name },
		max_health = health, resistances = not master and {{type = "fire", percent = 70}} or nil,
		collision_box = {{-edge, -edge}, {edge, edge}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
		crafting_categories = {category}, crafting_speed = master and 2 or 1,
		energy_source = {
			type = "electric", input_priority = "secondary", usage_priority = "secondary-input",
			emissions_per_minute = { pollution = pollution },
		},
		energy_usage = power, module_slots = 2,
		allowed_effects = { "consumption", "speed", "productivity", "pollution" },
	}
end

function M.drill(master)
	local drill = machine(master and "y_mc_underground_drill" or "y-underground-drill",
		master and "entity/mc_digger_icon.png" or "icons/deep-drill-v1-icon.png",
		master and 600 or 200, 1.2, "yuoki-raw-material", "400kW", 2, master)
	drill.working_sound = {
		sound = { filename = "__base__/sound/electric-mining-drill.ogg", volume = 0.75 }, apparent_volume = 1.5,
	}
	drill.graphics_set = { animation = { layers = {{
		filename = master and "__Yuoki__/graphics/entity/mc_digger_sheet.png" or "__Yuoki__/graphics/entity/std_digger_sheet.png",
		priority = "medium", width = 256, height = 256, frame_count = 16, line_length = 4,
		scale = 0.5, shift = {0.5, -0.4},
	}} } }
	drill.ingredient_count = 1
	if master then drill.allowed_effects = { "consumption", "speed", "pollution" } end
	return drill
end

local function washer_box(flow, direction, y)
	return {
		volume = 200, production_type = flow, pipe_covers = pipecoverspictures(),
		pipe_connections = {
			{ flow_direction = flow, direction = direction, position = {1, y} },
			{ flow_direction = flow, direction = direction, position = {-1, y} },
		},
		secondary_draw_orders = { north = -1 },
	}
end

function M.washer(master)
	local washer = machine(master and "y_mc_dirtwasher" or "y-dirtwasher",
		master and "entity/mc_washer_icon.png" or "icons/dw.png",
		master and 300 or 100, 1.3, "yuoki-archaeology-wash", master and "500kW" or "350kW", master and 2.5 or 3, master)
	local function sheet(vertical)
		local file
		if master then
			file = vertical and "washer_mc_ns_sheet.png" or "washer_mc_we_sheet.png"
		else
			file = vertical and "washer-ns.png" or "washer-ew.png"
		end
		local size = master and 256 or 128
		return {
			filename = "__Yuoki__/graphics/entity/" .. file, priority = "medium", width = size, height = size,
			frame_count = 16, animation_speed = 0.7, shift = vertical and {0.5, -0.25} or {0.47, 0},
			line_length = master and 4 or nil, scale = master and 0.5 or nil,
		}
	end
	washer.graphics_set = { animation = {north = sheet(true), east = sheet(false), south = sheet(true), west = sheet(false)} }
	washer.fluid_boxes = {
		washer_box("input", defines.direction.north, -0.9), washer_box("output", defines.direction.south, 0.9),
	}
	washer.fluid_boxes_off_when_no_fluid_recipe = true
	washer.fast_replaceable_group = "j-washer"
	washer.quality_affects_energy_usage = true
	washer.energy_usage_quality_multiplier = yi.lib.get_quality_multiplier()
	washer.ingredient_count = master and 3 or 2
	if master then
		washer.module_slots = 3
		washer.allowed_effects = { "consumption", "speed", "pollution", "productivity" }
	else
		washer.next_upgrade = "y_mc_dirtwasher"
	end
	return washer
end

return M
