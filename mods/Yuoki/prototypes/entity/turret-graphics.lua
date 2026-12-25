-- The turret head includes its own base. Keep the mandatory base layer transparent.
local function base()
	return { base_visualisation = {animation = {layers = {{
		filename = "__core__/graphics/empty.png", priority = "high",
		width = 1, height = 1, shift = {0, 0}, direction_count = 1,
		frame_count = 1, line_length = 1, axially_symmetrical = false,
	}}}} }
end

local function apply(turret, place, sheet, size, columns, x, y, place_columns)
	local function head(file, directions, length, mode)
		return {
			filename = "__Yuoki__/graphics/entity/defense/" .. file, priority = "medium",
			width = size, height = size, shift = {x, y},
			direction_count = directions, frame_count = 1, line_length = length,
			axially_symmetrical = false, run_mode = mode,
		}
	end
	turret.folded_animation = head(place, 8, 1)
	turret.preparing_animation = head(place, 8, place_columns)
	turret.prepared_animation = head(sheet, 64, columns)
	turret.folding_animation = head(place, 8, place_columns, "backward")
	turret.graphics_set = base()
	return turret
end

return {base = base, apply = apply}
