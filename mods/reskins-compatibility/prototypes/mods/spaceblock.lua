-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not mods["spaceblock"] then
	return
end

-- Fix one-off entities
local fixes = {
	["spaceblock-matter-furnace"] = {
		type_name = "furnace",
		icon = "__base__/graphics/icons/stone-furnace.png",
	},
	["spaceblock-matter-refinery"] = {
		type_name = "assembling-machine",
		icon = "__base__/graphics/icons/chemical-plant.png",
	},
}

for name, map in pairs(fixes) do
	---@type DeferrableIconData
	local deferrable_icon = {
		name = name,
		type_name = map.type_name,
		icon_data = {
			{
				icon = map.icon,
				icon_size = 64,
				scale = 0.5,
				tint = { r = 0.85, g = 0.5, b = 1, a = 1 },
			},
		},
	}

	reskins.lib.icons.assign_deferrable_icon(deferrable_icon)
end

---
---Make the base boiler icons.
---
---Uses masked sprites from Artisanal Reskin's: Bob's Mods, if available and enabled.
---
---@param tint data.Color # The tint to apply to the icon.
---@return data.IconData[] # The icons to use for the boiler.
---@nodiscard
local function make_boiler_icons_base(tint)
	---@type data.IconData[]
	local icon_data

	if reskins.bobs and reskins.bobs.triggers.power.items then
		icon_data = {
			{
				icon = "__reskins-bobs__/graphics/icons/power/boiler/boiler-icon-base-baked.png",
				icon_size = 64,
			},
			{
				icon = "__reskins-bobs__/graphics/icons/power/boiler/boiler-icon-mask.png",
				icon_size = 64,
				tint = util.get_color_with_alpha(tint, 0),
			},
		}
	else
		icon_data = {
			{
				icon = "__base__/graphics/icons/boiler.png",
				icon_size = 64,
				tint = tint,
			},
		}
	end

	return icon_data
end

---
---Ensure a tint is formatted as expected by reskins.lib functions
---
---@param color any
---@return data.Color
local function format_tint(color)
	---@type data.Color
	local tint = {
		r = color.r or color[1],
		g = color.g or color[2],
		b = color.b or color[3],
		a = color.a or color[4] or 1,
	}

	return tint
end

local boilers = {}

---@param resource_name string
---@param fluid data.FluidPrototype
local function reskin_boiler_icons(resource_name, fluid)
	local name = "spaceblock-dupe-boiler-" .. resource_name
	local item, entity, recipe = data.raw.item[name], data.raw.boiler[name], data.raw.recipe[name]

	if not item or not entity or not recipe then
		return
	end

	local icon_tint = reskins.bobs and reskins.bobs.triggers.power.items and format_tint(fluid.base_color) or format_tint(fluid.flow_color)
	local entity_tint = reskins.bobs and reskins.bobs.triggers.power.entities and format_tint(fluid.base_color) or format_tint(fluid.flow_color)

	---@type PrototypeIconSource
	local fluid_icon_source = {
		name = fluid.name,
		type_name = "fluid",
		shift = { -8, 8 },
		scale = 0.5,
	}

	local icons_base = make_boiler_icons_base(icon_tint)
	local icons = reskins.lib.icons.add_icons_from_sources_to_icons(icons_base, { fluid_icon_source })

	-- These three targets deliberately share the same stack.
	recipe.icons = icons
	entity.icons = icons
	boilers[name] = { tint = entity_tint }
	item.icons = icons
end

-- Share only the read-only corner specifications. Source layers are read
-- afresh for every output, including subsequent outputs of the same kind.
local refinery = { { name = "spaceblock-matter-refinery", type_name = "assembling-machine", shift = { -8, 8 }, scale = 0.5 } }
local furnace = { { name = "spaceblock-matter-furnace", type_name = "furnace", shift = { -8, 8 }, scale = 0.5 } }
local function reskin_result(resource_name, name, kind)
	local fluid = kind == "fluid"
	local product = data.raw[fluid and "fluid" or "item"][name]
	if not product then return end
	if fluid then reskin_boiler_icons(resource_name, product) end
	local prefix = fluid and "spaceblock-dupe-boil-" or "spaceblock-dupe-smelt-"
	local recipe = data.raw.recipe[prefix .. resource_name]
	if recipe then
		local base = reskins.lib.icons.get_icon_from_prototype_by_reference(product)
		recipe.icons = reskins.lib.icons.add_icons_from_sources_to_icons(base, fluid and refinery or furnace)
	end
end

-- The last applicable result wins. A results list takes priority even when empty.
for name, resource in pairs(data.raw.resource) do
	local mine = resource.minable
	if mine.results then
		for _, result in pairs(mine.results) do reskin_result(name, result.name or result, result.type) end
	elseif mine.result then
		reskin_result(name, mine.result, "item")
	end
end

if reskins.bobs and reskins.bobs.triggers.power.entities then
	-- Set input parameters
	local inputs = {
		type = "boiler",
		base_entity_name = "boiler",
		mod = "bobs",
		group = "power",
		particles = { ["big"] = 3 },
		make_icons = false,
	}

	for name, map in pairs(boilers) do
		---@type data.BoilerPrototype
		local entity = data.raw[inputs.type][name]

		-- Check if entity exists, if not, skip this iteration
		if not entity then
			goto continue
		end

		inputs.tint = map.tint

		reskins.lib.setup_standard_entity(name, 0, inputs)

		-- Fetch remnant
		local remnant = data.raw["corpse"][name .. "-remnants"]

		-- Reskin remnants
		remnant.animation = {
			layers = {
				-- Base
				{
					filename = "__reskins-bobs__/graphics/entity/power/boiler/remnants/boiler-remnants-baked.png",
					width = 274,
					height = 220,
					direction_count = 4,
					shift = util.by_pixel(-0.5, -3),
					scale = 0.5,
				},
				-- Mask
				{
					-- Reuse the north/east mask frames for south/west.
					stripes = util.multiplystripes(2, {
						{ filename = "__reskins-bobs__/graphics/entity/power/boiler/remnants/boiler-remnants-mask.png", width_in_frames = 1, height_in_frames = 2 },
					}),
					blend_mode = "additive",
					width = 274,
					height = 220,
					direction_count = 4,
					shift = util.by_pixel(-0.5, -3),
					tint = inputs.tint,
					scale = 0.5,
				},
			},
		}

		-- Reskin entities
		reskins.compatibility.set_boiler_structures(entity, {
			north = {
				layers = {
					-- Base
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-N-idle-baked.png",
						priority = "extra-high",
						width = 269,
						height = 221,
						shift = util.by_pixel(-1.25, 5.25),
						scale = 0.5,
					},
					-- Mask
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-N-idle-mask.png",
						priority = "extra-high",
						width = 269,
						height = 221,
						shift = util.by_pixel(-1.25, 5.25),
						tint = inputs.tint,
						blend_mode = "additive",
						scale = 0.5,
					},
					-- Shadow
					{
						filename = "__base__/graphics/entity/boiler/boiler-N-shadow.png",
						priority = "extra-high",
						width = 274,
						height = 164,
						scale = 0.5,
						shift = util.by_pixel(20.5, 9),
						draw_as_shadow = true,
					},
				},
			},
			east = {
				layers = {
					-- Base
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-E-idle-baked.png",
						priority = "extra-high",
						width = 216,
						height = 301,
						shift = util.by_pixel(-3, 1.25),
						scale = 0.5,
					},
					-- Color mask
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-E-idle-mask.png",
						priority = "extra-high",
						width = 216,
						height = 301,
						shift = util.by_pixel(-3, 1.25),
						tint = inputs.tint,
						blend_mode = "additive",
						scale = 0.5,
					},
					-- Shadow
					{
						filename = "__base__/graphics/entity/boiler/boiler-E-shadow.png",
						priority = "extra-high",
						width = 184,
						height = 194,
						scale = 0.5,
						shift = util.by_pixel(30, 9.5),
						draw_as_shadow = true,
					},
				},
			},
			south = {
				layers = {
					-- Base
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-S-idle-baked.png",
						priority = "extra-high",
						width = 260,
						height = 192,
						shift = util.by_pixel(4, 13),
						scale = 0.5,
					},
					-- Mask
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-S-idle-mask.png",
						priority = "extra-high",
						width = 260,
						height = 192,
						shift = util.by_pixel(4, 13),
						tint = inputs.tint,
						blend_mode = "additive",
						scale = 0.5,
					},
					-- Shadow
					{
						filename = "__base__/graphics/entity/boiler/boiler-S-shadow.png",
						priority = "extra-high",
						width = 311,
						height = 131,
						scale = 0.5,
						shift = util.by_pixel(29.75, 15.75),
						draw_as_shadow = true,
					},
				},
			},
			west = {
				layers = {
					-- Base
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-W-idle-baked.png",
						priority = "extra-high",
						width = 196,
						height = 273,
						shift = util.by_pixel(1.5, 7.75),
						scale = 0.5,
					},
					-- Mask
					{
						filename = "__reskins-bobs__/graphics/entity/power/boiler/boiler-W-idle-mask.png",
						priority = "extra-high",
						width = 196,
						height = 273,
						shift = util.by_pixel(1.5, 7.75),
						tint = inputs.tint,
						blend_mode = "additive",
						scale = 0.5,
					},
					-- Shadow
					{
						filename = "__base__/graphics/entity/boiler/boiler-W-shadow.png",
						priority = "extra-high",
						width = 206,
						height = 218,
						scale = 0.5,
						shift = util.by_pixel(19.5, 6.5),
						draw_as_shadow = true,
					},
				},
			},
		})

		entity.fluid_box.pipe_covers = pipecoverspictures()
		entity.output_fluid_box.pipe_covers = pipecoverspictures()

		-- Handle ambient-light
		entity.energy_source.light_flicker = {
			color = { 0, 0, 0 },
			minimum_light_size = 0,
			light_intensity_to_size_coefficient = 0,
		}

		-- Label to skip to next iteration
		::continue::
	end
end
