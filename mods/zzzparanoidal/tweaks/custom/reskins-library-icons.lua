-- Keep Paranoidal's shared icons without modifying the upstream Reskins Library.
local replacements = {}
for _, name in ipairs({ "gilded-copper-cable", "gold-plate", "rubber", "silicon-wafer" }) do
	replacements["__reskins-library__/graphics/icons/shared/items/" .. name .. ".png"] =
		"__zzzparanoidal__/graphics/reskins-library/" .. name .. ".png"
end

return replacements
