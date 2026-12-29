-- Prismatic Belts, Kirazy (MIT). Icon composition and the AAI insert.
local icons = require("__reskins-sprite-utils__.icons")
local sheets = require("__prismatic-belts__.prototypes.sheets")
local root = "__prismatic-belts__/graphics/"
local item_root = root .. "icons/aai-loaders/"
local tech_root = root .. "technology/aai-loaders/"
local M = {}

local function neutral(stem, size)
	return { icon = stem .. "-neutral-patch.png", icon_size = size, scale = 0.5, tint = { 1, 1, 1, 0 } }
end

local function colored(stem, size, patch_size, input)
	local base = sheets.opaque(input.base_tint)
	local r, g, b, a = 1, 1, 1, 1
	if input.mask_tint then r, g, b, a = sheets.rgba(input.mask_tint) end
	-- The baked base has already been attenuated by an opaque mask. A separate
	-- neutral patch maintains depth for tinted bases and translucent masks.
	if (not base or (base.r == 1 and base.g == 1 and base.b == 1)) and a == 1 then
		return {
			{ icon = stem .. "-base-baked.png", icon_size = size },
			{ icon = stem .. "-mask.png", icon_size = size, tint = { r = r, g = g, b = b, a = 0 } },
		}
	end
	return {
		{ icon = stem .. "-base.png", icon_size = size, tint = base },
		{ icon = stem .. "-mask.png", icon_size = size, tint = input.mask_tint },
		neutral(stem, patch_size),
	}
end

function M.belt(input, loader)
	local folder = loader and item_root or root .. "icons/standard/"
	local stem = folder .. (input.use_three_arrow_variant and "ub-transport-belt-icon" or "transport-belt-icon")
	local layers = colored(stem, 64, not loader and input.use_three_arrow_variant and 64 or 56, input)
	if input.arrow_tint then
		layers[#layers + 1] = { icon = stem .. "-arrows.png", icon_size = 64, tint = input.arrow_tint }
	end
	return layers
end

function M.technology(input)
	-- Do not bake the translucent edges of Logistics into the base.
	local stem = root .. "technology/standard/logistics-technology"
	local layers = {
		{ icon = stem .. "-base.png", icon_size = 256, tint = sheets.opaque(input.base_tint) },
		{ icon = stem .. "-mask.png", icon_size = 256, tint = input.structure_tint or input.mask_tint },
		{ icon = stem .. "-mask-belts.png", icon_size = 256, tint = input.mask_tint },
	}
	if input.arrow_tint then
		layers[#layers + 1] = { icon = stem .. "-mask-arrows.png", icon_size = 256, tint = input.arrow_tint }
	end
	layers[#layers + 1] = neutral(stem, 224)
	return layers
end

function M.assign(target, layers, pictures)
	if layers then icons.assign_icons_to_prototype_and_related_prototypes(target.name, target.type, layers, pictures) end
end

local function insert_patch(target, input, is_tech)
	if not (target and target.icons and target.icons[1]) then return end
	local parts = icons.get_icon_from_prototype(target)
	local folder = is_tech and tech_root or item_root
	-- A second transformation of this tier must replace the insert, not cover
	-- the first insert with another. Leave third-party layers in their order.
	local next_layer = 2
	while parts[next_layer] and parts[next_layer].icon:sub(1, #folder) == folder do
		next_layer = next_layer + 1
	end
	if not parts[next_layer] then return end
	local patch
	if is_tech then
		local stem = tech_root .. (input.use_three_arrow_variant and "ub-loader" or "loader") .. "-technology-icon"
		patch = colored(stem, 256, 208, input)
		if input.use_three_arrow_variant then
			local arrow = util.copy(parts[next_layer])
			arrow.icon, arrow.icon_size = stem .. "-arrow.png", 256
			patch[#patch + 1] = arrow
		end
	else
		patch = M.belt(input, true)
	end
	-- The extracted parts are already detached. Assignment normalizes the
	-- new insert and makes independent copies for every related prototype.
	local layers = { parts[1] }
	for _, layer in ipairs(patch) do layers[#layers + 1] = layer end
	for i = next_layer, #parts do layers[#layers + 1] = parts[i] end
	local owned = not is_tech and reskins and reskins.compatibility and reskins.compatibility.loader_pictures
	local item = owned and data.raw.item[target.name]
	if item and item.pictures and owned[target.name] == item.pictures then
		-- The donor layers already have dimensions. Only the new insert needs
		-- them before the ground sprite is built. Never modify a shared tint.
		if icons.layer_dimensions then
			for _, layer in ipairs(patch) do
				layer.icon_size, layer.scale = icons.layer_dimensions(layer, "default")
			end
		else
			-- Older Sprite Utils versions expose only the copying API.
			layers = icons.add_missing_icons_defaults(layers, "default")
		end
		local art = reskins.lib.tiers.remove_tier_labels_from_icons(layers)
		M.assign(target, layers, reskins.lib.sprites.create_sprite_from_icons(art))
		owned[target.name] = item.pictures
	else
		M.assign(target, layers)
	end
	return true
end

function M.patch_loader(entity, input)
	local name = entity.name
	if name ~= "aai-loader" then
		if not name:find("^aai%-") then return end
		if not (name:find("^aai%-.+%-loader$") or name:find("^aai%-.+%-lane%-filtering$") or name:find("^aai%-.+%-stacking$")) then return end
	end
	if insert_patch(entity, input, false) then
		local recipe = data.raw.recipe[name]
		if recipe and not recipe.main_product then
			recipe.icon, recipe.icon_size, recipe.icons = nil, nil, util.copy(entity.icons)
		end
	end
	insert_patch(data.raw.technology[name], input, true)
	insert_patch(data.raw.technology[name .. "-stacking"], input, true)
end

return M
