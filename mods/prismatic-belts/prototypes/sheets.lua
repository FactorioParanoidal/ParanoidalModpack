-- Prismatic Belts, Kirazy (MIT). Running sheets, frozen patches and remains.
local meld = require("meld")
local util = require("util")
local colors = require("__reskins-sprite-utils__.colors")
local enums = require("__prismatic-belts__.prototypes.defines")
local speeds, presets = enums.belt_sprites, enums.belt_presets
local root = "__prismatic-belts__/graphics/"
local standard = root .. "entity/standard/"
local frame_counts = { [speeds.standard] = 16, [speeds.fast] = 32, [speeds.turbo] = 64 }
local sheets = {}

-- Compare channels without allocating a temporary Color for each candidate.
-- An explicit alpha participates in byte detection, a missing one stays opaque.
function sheets.rgba(tint)
	local r, g, b = tint.r or tint[1] or 0, tint.g or tint[2] or 0, tint.b or tint[3] or 0
	local a = tint.a or tint[4]
	local divisor = math.max(r, g, b, a or 0) > 1 and 255 or 1
	return r / divisor, g / divisor, b / divisor, a and a / divisor or 1
end

function sheets.normalize(tint)
	local r, g, b, a = sheets.rgba(tint)
	return { r = r, g = g, b = b, a = a }
end

function sheets.opaque(tint)
	if not tint then return nil end
	local color = sheets.normalize(tint)
	color.a = 1
	return color
end

function sheets.frozen(speed)
	if not mods["space-age"] then return nil end
	return {
		filename = standard .. "transport-belt-" .. speed .. "-frozen.png",
		priority = "extra-high", size = 128, scale = 0.5, line_length = 1, direction_count = 20,
	}
end

local function moving(file, speed)
	return {
		filename = file, priority = "extra-high", width = 128, height = 128, scale = 0.5,
		frame_count = frame_counts[speed], direction_count = 20,
	}
end

local function wreck(file)
	return {
		filename = file, line_length = 1, width = 106, height = 102, frame_count = 1,
		variation_count = 1, axially_symmetrical = false, direction_count = 4,
		shift = util.by_pixel(1, -0.5), scale = 0.5,
	}
end

local function colored_layers(input, stem, build, speed)
	local base = build(stem .. "-base.png", speed)
	base.tint = sheets.opaque(input.base_tint)
	base.tint_as_overlay = input.base_tint ~= nil and input.tint_base_as_overlay ~= false
	local layers = { base }
	if not input.omit_mask_layer then
		local mask = build(stem .. "-mask.png", speed)
		mask.tint, mask.tint_as_overlay = input.mask_tint, input.tint_mask_as_overlay ~= false
		layers[#layers + 1] = mask
	end
	if input.arrow_tint then
		local arrows = build(stem .. "-arrows.png", speed)
		arrows.tint, arrows.tint_as_overlay = input.arrow_tint, input.tint_arrow_as_overlay
		arrows.blend_mode = input.arrow_blend_mode or "additive-soft"
		layers[#layers + 1] = arrows
	end
	return layers
end

local function complete(speed, animation, alternate)
	return meld({
		alternate = alternate, animation_set = animation, frozen_patch = sheets.frozen(speed),
	}, belt_reader_gfx)
end

function sheets.running(input, fallback)
	local speed = input.belt_sprites or fallback or speeds.standard
	local layers = colored_layers(input, standard .. "transport-belt-" .. speed, moving, speed)
	return complete(speed, { layers = layers }, speed == speeds.turbo)
end

function sheets.remains(input)
	local layers = colored_layers(input, standard .. "remnants/transport-belt-remnants", wreck)
	return make_rotated_animation_variations_from_sheet(2, { layers = layers })
end

-- Only materialize selected presets. Every call returns independent reader,
-- sprite, icon and remnant tables, including the two 32-frame colour variants.
local palette = {
	[presets.standard] = { "transport-belt", "logistics", speeds.standard, "ffffb726" },
	[presets.fast] = { "fast-transport-belt", "logistics-2", speeds.fast, "fff22318" },
	[presets.express] = { "express-transport-belt", "logistics-3", speeds.fast, "ff33b4ff" },
	[presets.turbo] = { "turbo-transport-belt", "turbo-transport-belt", speeds.turbo, "ff94cc33" },
}

-- Public presets are complete. The Base adapter can decline art for a
-- missing target without constructing two remnant variations just to drop them.
function sheets.preset(id, with_remnants, with_technology)
	local row = palette[id]
	if not row then return nil end
	local name, technology, speed, tint = table.unpack(row)
	local group = id == presets.turbo and "space-age/" or "base/"
	local folder = root .. "entity/" .. group .. name .. "/"
	local sprite = moving(folder .. name .. ".png", speed)
	local preset = { belt_animation_set = complete(speed, sprite, speed == speeds.turbo or nil) }
	if with_remnants ~= false then
		local remains = wreck(folder .. "remnants/" .. name .. "-remnants.png")
		preset.remnants_animation = make_rotated_animation_variations_from_sheet(2, remains)
	end
	preset.icon = { icon = root .. "icons/" .. group .. name .. ".png", icon_size = 64 }
	if with_technology ~= false then
		preset.technology_icon = { icon = root .. "technology/" .. group .. technology .. ".png", icon_size = 256 }
	end
	preset.tint = colors.from_argb(tint)
	return preset
end

function sheets.assign_remains(name, animation)
	local belt = data.raw["transport-belt"][name]
	if not belt then return end
	local conventional = name .. "-remnants"
	local owned = "prismatic-belts-" .. conventional
	-- Do not repaint a shared corpse such as small-remnants. Prefer an existing
	-- conventional corpse; repeated calls also recognize our own fallback.
	local corpse = data.raw.corpse[conventional] or data.raw.corpse[owned]
	local register = not corpse
	if register then
		local item = data.raw.item[name]
		corpse = {
			type = "corpse", name = owned,
			localised_name = { "prismatic-belts.remnants-name", belt.localised_name or { "entity-name." .. name } },
			flags = { "placeable-neutral", "not-on-map" }, subgroup = "belt-remnants",
			order = item and item.order and item.order .. "-a[" .. conventional .. "]" or "a-a-a",
			selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } }, tile_width = 1, tile_height = 1,
			selectable_in_game = false, time_before_removed = 60 * 60 * 15, final_render_layer = "remnants",
		}
	end
	corpse.icons, corpse.icon, corpse.icon_size = table.deepcopy(belt.icons), belt.icon, belt.icon_size
	corpse.animation = animation
	if register then data:extend({ corpse }) end
	if corpse.name == owned or belt.corpse == owned then belt.corpse = corpse.name end
end

return sheets
