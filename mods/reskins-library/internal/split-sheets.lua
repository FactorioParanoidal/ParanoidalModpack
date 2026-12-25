-- Standalone C1 fallback. Paranoidal splits a wider set after IC's copies.
-- Each entry: frame width, height, count, columns; motion x, y, width, height.
local kinds = { "assembling-machine", "generator", "furnace", "sprite", "spider-unit" }

return function(sheets)
	local seen = {}
	local function split(node)
		if type(node) ~= "table" or seen[node] then return end
		seen[node] = true
		local spec = sheets[node.filename]
		if not spec then
			for _, child in pairs(node) do
				if type(child) == "table" then split(child) end
			end
			return
		end
		local stem = node.filename:sub(1, -5) .. "-gfx-"
		if (node.frame_count or 1) == 1 then
			node.filename = stem .. "reference.png"
			return
		end
		local w, h, count, columns, x, y, cw, ch = table.unpack(spec)
		assert(node.width == w and node.height == h and node.frame_count == count and node.line_length == columns, node.filename)
		-- Move the original fields to one layer; only the second needs a deep copy.
		local base, motion = {}, table.deepcopy(node)
		for key, value in pairs(node) do base[key] = value; node[key] = nil end
		local shift, k = base.shift or { 0, 0 }, (base.scale or 1) / 32
		base.filename, base.frame_count, base.line_length = stem .. "static.png", 1, 1
		base.repeat_count = (base.frame_sequence and #base.frame_sequence or count) * (base.repeat_count or 1)
		base.frame_sequence = nil
		motion.filename, motion.width, motion.height = stem .. "animation.png", cw, ch
		motion.shift = { (shift.x or shift[1]) + (x + (cw - w) / 2) * k, (shift.y or shift[2]) + (y + (ch - h) / 2) * k }
		node.layers = { base, motion }
	end
	for _, kind in ipairs(kinds) do split(data.raw[kind]) end
end
