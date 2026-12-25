local excavation = require("prototypes.entity.excavation")
local pipe_picture = require("__base__.prototypes.entity.assembler-pictures").assembler2pipepictures

local function reactor_box(input)
	local flow = input and "input" or "output"
	return {
		volume = 200, production_type = flow, pipe_picture = table.deepcopy(pipe_picture),
		pipe_covers = pipecoverspictures(), filter = input and "water" or nil,
		pipe_connections = {{
			flow_direction = flow, direction = input and defines.direction.south or defines.direction.north,
			position = {0, input and 2.2 or -2.2},
		}},
	}
end

local reactor = {
	type = "assembling-machine", name = "y_obninsk_mc",
	icon_size = 64, icon = "__Yuoki__/graphics/entity/obninsk_mc_icon.png",
	flags = { "placeable-neutral", "player-creation" },
	minable = { mining_time = 0.5, result = "y_obninsk_mc" }, max_health = 1500, corpse = "big-remnants",
	resistances = {{ type = "fire", percent = 80 }}, fluid_boxes = { reactor_box(true), reactor_box(false) },
	collision_box = {{-2.25, -2.25}, {2.25, 2.25}}, selection_box = {{-2.5, -2.5}, {2.5, 2.5}},
	graphics_set = {
		animation = { layers = {{
			filename = "__Yuoki__/graphics/entity/obninsk_mc.png", priority = "extra-high",
			width = 420, height = 360, shift = {0.6, 0.2}, scale = 0.5, frame_count = 1, line_length = 1,
		}} },
		working_visualisations = {{
			animation = {
				filename = "__Yuoki__/graphics/entity/obninsk-reactor_wns.png", priority = "extra-high",
				width = 210, height = 180, shift = {0.6, 0.2}, frame_count = 1, line_length = 1,
			},
			light = { intensity = 0.7, size = 9.9, shift = {0, 0}, color = {r = 0.7, g = 0, b = 0.7} },
		}},
	},
	crafting_categories = { "yuoki_mf" }, crafting_speed = 1,
	energy_source = {
		type = "burner", fuel_categories = { "yfusion" }, effectivity = 0.7, fuel_inventory_size = 1,
		emissions_per_minute = {pollution = 700}, smoke = {{ name = "smoke", deviation = {0.1, 0.1}, frequency = 0.1 }},
	},
	allowed_effects = { "pollution" }, energy_usage = "35MW", ingredient_count = 3,
}

-- Keep recipe, item and machine together. The final sign prices are set in paranoidal/economy.
local function register(machine, original, signs, fame, is_reactor)
	local name = machine.name
	local recipe = {
		type = "recipe", name = name, main_product = name,
		group = "yuoki-energy", subgroup = "y_mastercrafted", order = is_reactor and "b-a5" or "g-b2",
		ingredients = {
			{ type = "item", name = original, amount = 1 },
			{ type = "item", name = "y_rwtechsign", amount = signs },
		},
		results = {{ type = "item", name = name, amount = 1 }},
	}
	if fame then recipe.results[2] = { type = "item", name = "y-fame", amount = fame } end
	if not is_reactor then recipe.enabled, recipe.icon, recipe.icon_size = true, machine.icon, 64 end
	local item = {
		type = "item", name = name, place_result = name, icon_size = 64, icon = machine.icon,
		group = "yuoki-energy", subgroup = "y_mastercrafted", stack_size = is_reactor and 5 or 20,
		order = is_reactor and "b[steam-power]-a5" or nil,
	}
	data:extend({recipe, item, machine})
end

register(reactor, "y-obninsk-reactor", 10000, 2, true)
register(excavation.drill(true), "y-underground-drill", 4000, 1)
register(excavation.washer(true), "y-dirtwasher", 2500)
