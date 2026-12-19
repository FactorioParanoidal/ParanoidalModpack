local icons = require("__reskins-sprite-utils__.icons")

return function(belt_name, splitter_name, lane_name)
	local lanes = data.raw["lane-splitter"]
	local target = lanes and lanes[lane_name]
	local belt = data.raw["transport-belt"][belt_name]
	local splitter = data.raw.splitter[splitter_name]
	if not (target and belt and splitter) then return end
	if not (belt.icon or belt.icons) or not (splitter.icon or splitter.icons) then return end
	local badge = icons.transform_icon(icons.get_icon_from_prototype(belt), 0.5, { 8, -8 })
	icons.assign_deferrable_icon({
		name = target.name, type_name = target.type,
		icon_data = icons.compose_icons("default", icons.get_icon_from_prototype(splitter), badge),
	})
end
