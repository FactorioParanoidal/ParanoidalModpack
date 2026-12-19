-- Copyright (c) 2024 Kirazy. See LICENSE.md.
-- Shared by the base chests and Extended Angels. All pictures are fresh;
-- higher tiers add the compatibility overlay after the base shadow and light.
local storage = {}
local lib = reskins.lib
local root = "__reskins-angels__/graphics/entity/addons-storage/"
local colors = {
	["active-provider"] = "#760fd6", ["passive-provider"] = "#ff0000", storage = "#ba7713",
	buffer = "#00bf13", requester = "#227dae",
}
storage.modes = { "active-provider", "buffer", "passive-provider", "requester", "storage" }

function storage.tint(mode) return util.color(colors[mode] or "#403630") end

function storage.sprite(file, width, height, x, y)
	return {
		filename = file .. ".png", priority = "extra-high", width = width, height = height,
		shift = util.by_pixel(x, y), scale = 0.5,
	}
end

function storage.base(kind, mode)
	return mode and "logistic-" .. kind .. "-" .. mode or kind
end

function storage.picture(kind, mode)
	local folder = root .. kind .. "/"
	local body = folder .. storage.base(kind, mode)
	local prefix = folder .. (mode and "logistic-" or "") .. kind
	local layers, sprite = {}, storage.sprite
	if kind == "warehouse" then
		layers[1] = sprite(body, 391, 446, -0.5, -15)
		layers[2] = sprite(prefix .. "-shadow", 592, 276, 52.5, 30.5)
		if mode then layers[3] = sprite(prefix .. "-light", 9, 28, 71.5, -104) end
	else
		layers[1] = sprite(body, 135, 169, -0.5, mode and -10.5 or -10)
		layers[2] = sprite(prefix .. "-shadow", 209, 97, 18.5, 8.5)
		if mode then layers[3] = sprite(prefix .. "-light", 5, 15, 20.5, -41.5) end
	end
	layers[2].draw_as_shadow = true
	if mode then layers[3].draw_as_light = true end
	return { layers = layers }
end

local function apply(kind, mode)
	local warehouse = kind == "warehouse"
	local name = "angels-" .. kind
	if mode then name = (warehouse and "angels-warehouse-" or "angels-logistic-chest-") .. mode end
	local class = mode and "logistic-container" or "container"
	local entity = data.raw[class][name]
	if not entity then return end
	lib.setup_standard_entity(name, 0, {
		type = class, mod = "angels", group = "addons-storage", make_remnants = false,
		icon_name = kind, icon_base = storage.base(kind, mode), tint = storage.tint(mode), icon_layers = 1,
		base_entity_name = warehouse and "oil-refinery" or "storage-tank",
		particles = warehouse and { ["big-tint"] = 5, medium = 2 } or { big = 1 },
	})
	entity.picture = storage.picture(kind, mode)
end

function storage.apply_family(logistic)
	if not reskins.angels then return end
	local flags = reskins.angels.triggers
	local function family(kind)
		if not logistic then return apply(kind) end
		for _, mode in ipairs(storage.modes) do apply(kind, mode) end
	end
	if flags.storage.entities then family("warehouse") end
	if flags.industries.entities then family("big-chest") end
end

return storage
