-- Each sheet consists of a still cut-out and an animation of the moving parts.
local M = {}
local root = "__reskins-angels__/graphics/entity/"
local sheets = {
	salination = { "refining/salination-plant/salination-plant-base-baked", 484, 540, 36, true },
	ore_sorting = { "refining/ore-sorting-facility/ore-sorting-facility-baked", 449, 458, 40, true },
	induction_idle = { "smelting/induction-furnace/induction-furnace-idle-baked", 326, 315, 36 },
	induction_working = { "smelting/induction-furnace/induction-furnace-working-baked", 288, 312, 36 },
	induction_idle_flipped = { "smelting/induction-furnace/induction-furnace-idle-baked-flipped", 326, 315, 36 },
	induction_working_flipped = { "smelting/induction-furnace/induction-furnace-working-baked-flipped", 288, 310, 36 },
}

sheets.crusher = { "refining/ore-crusher/ore-crusher-baked", 189, 214, 16, true }
sheets.filter = { "petrochem/air-filter/air-filter-baked", 256, 256, 36, true }
-- Width, height, centre displacement in sheet pixels.
local crops = {
	salination = {375, 408, 22.5, -44}, ore_sorting = {340, 381, 7.5, -38.5},
	induction_idle_flipped = {273, 226, -0.5, -41.5},
	crusher = {128, 199, -1.5, -7.5}, filter = {152, 171, -16, 3.5},
}
local previews = {}
for _, spec in pairs(sheets) do
	if spec[5] then
		local stem = root .. spec[1]
		previews[stem .. "-gfx-static.png"] = {
			animation = stem .. "-gfx-animation.png", reference = stem .. "-gfx-reference.png",
		}
	end
end

function M.split(name, layer)
	local spec = sheets[name]
	assert(layer.width == spec[2] and layer.height == spec[3] and layer.frame_count == spec[4]
		and layer.line_length == (name == "ore_sorting" and 10 or name == "crusher" and 4 or 6), "Unexpected split sheet geometry: " .. name)
	assert(not (layer.layers or layer.stripes or layer.filenames or layer.position or layer.allow_reducing_frames)
		and (layer.x or 0) == 0 and (layer.y or 0) == 0 and (layer.direction_count or 1) == 1
		and (not layer.run_mode or layer.run_mode == "forward"), "Unexpected split sheet layout: " .. name)
	local cycle = layer.frame_count
	if layer.frame_sequence then
		cycle = #layer.frame_sequence
		for _, frame in ipairs(layer.frame_sequence) do
			assert(frame >= 1 and frame <= layer.frame_count and frame == math.floor(frame), "Invalid split sheet frame: " .. name)
		end
	end
	local repeats = cycle * (layer.repeat_count or 1)
	assert(repeats >= 1 and repeats <= 255 and repeats == math.floor(repeats), "Invalid split sheet repeat count: " .. name)
	local stem = root .. spec[1]
	local base, animation = table.deepcopy(layer), table.deepcopy(layer)
	base.filename, animation.filename = stem .. "-gfx-static.png", stem .. "-gfx-animation.png"
	base.frame_count, base.line_length, base.repeat_count, base.frame_sequence = 1, 1, repeats, nil
	local crop = crops[name]
	if crop then
		local offset, k = layer.shift or {0, 0}, (layer.scale or 1) / 32
		animation.width, animation.height = crop[1], crop[2]
		animation.shift = {offset[1]+crop[3]*k, offset[2]+crop[4]*k}
	end
	return { layers = { base, animation } }
end

-- Only complete machine bodies use reference frames. Induction layers are working visualisations.
function M.first_frame(node)
	local layers = node.layers
	if not layers or #layers ~= 2 then return nil end
	local preview = previews[layers[1].filename]
	if not preview or layers[2].filename ~= preview.animation then return nil end
	local frame = table.deepcopy(layers[1])
	frame.filename = preview.reference
	return frame
end

return M
