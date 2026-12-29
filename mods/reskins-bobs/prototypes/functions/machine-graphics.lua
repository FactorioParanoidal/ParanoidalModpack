-- Copyright (c) 2024 Kirazy. See LICENSE.
local sheets = require("__reskins-bobs__/machine-sheets")

-- Only freshly constructed layers enter here. Standalone centrifuges and
-- horizontal engines split in data; vertical engines split with their copies
-- in final fixes. In the pack leave all five intact until after IC previews.
return function(filename, x, y, priority, defer)
	local width, height, frames, columns, left, top, w, h = table.unpack(sheets[filename])
	local base = {
		filename = filename, priority = priority, scale = 0.5, width = width, height = height,
		frame_count = frames, line_length = columns, shift = util.by_pixel(x, y),
	}
	if mods["zzzparanoidal"] or defer then return base end

	local stem = filename:sub(1, -5) .. "-gfx-"
	base.filename, base.frame_count, base.line_length, base.repeat_count = stem .. "static.png", 1, 1, frames
	if left then
		x = x + (left + (w - width) / 2) * base.scale
		y = y + (top + (h - height) / 2) * base.scale
	end
	local motion = {
		filename = stem .. "animation.png", priority = priority, scale = base.scale,
		width = w or width, height = h or height,
		frame_count = frames, line_length = columns, shift = util.by_pixel(x, y),
	}
	return { layers = { base, motion } }
end
