-- Exact 4x2 binary coverage, two exposure levels, 128x80 addressable samples.
-- Every mask exists: there is no lossy template dictionary or missing-mask fallback.
local Spectrum = require "scripts.quantum.spectrum"
local M = {
	columns = 32, rows = 40, tile_width = 12, tile_height = 6, sheet_columns = 32,
	width = 64, height = 40, resolution = 2, patterns = 255,
	ink = {"667f98", "66e8ee", "baa0ff", "ffa76a", "82f4ae", "7cbaff", "90ffea", "ff836e", "fbd06e"},
	background = "000000", vacuum = 1, ingress = 7, egress = 8, power = 9,
}
M.phase = Spectrum.phase
M.rotate = Spectrum.build(M.ink, 2, 6)
M.last = #M.ink * 2 * M.patterns
function M.tile(ink, mask, bright)
	return mask == 0 and 0 or ((ink - 1) * 2 + (bright and 1 or 0)) * 255 + mask
end
function M.pattern(tile) return tile and tile > 0 and ((tile - 1) % 255 + 1) or 0 end
function M.exposure(tile) return tile and tile > 0 and math.floor((tile - 1) / 255) % 2 or 0 end
function M.pigment(tile) return tile and tile > 0 and math.floor((tile - 1) / 510) + 1 or 0 end
function M.sprite(tile) return "pds-quantum-hd-" .. tile end
return M
