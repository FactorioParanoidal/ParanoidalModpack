-- Copyright (c) 2024 Kirazy. See LICENSE.md.
-- Matched base and mask for baked chemical plant and refinery sheets. Allocate
-- independent shifts; downstream miniature skins may rescale either layer.
local util = require("util")
return function(stem, tint, width, height, x, y, frames, columns, directions)
	local function layer(suffix)
		return {
			filename = stem .. suffix .. ".png", width = width, height = height,
			shift = util.by_pixel(x, y), scale = 0.5,
			frame_count = frames, line_length = columns, direction_count = directions,
		}
	end
	local mask = layer("-mask")
	mask.blend_mode, mask.tint = "additive", tint
	return { layer("-baked"), mask }
end
