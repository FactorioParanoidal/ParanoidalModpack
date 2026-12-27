local icons = require("__reskins-sprite-utils__.icons")

return function(belt_name, splitter_name, lane_name)
	local lanes = data.raw["lane-splitter"]
	local target = lanes and lanes[lane_name]
	local belt = data.raw["transport-belt"][belt_name]
	local splitter = data.raw.splitter[splitter_name]
	if not (target and belt and splitter) then return end
	if not (belt.icon or belt.icons) or not (splitter.icon or splitter.icons) then return end
	local layers = icons.add_icons_from_prototype_to_icons(icons.get_icon_from_prototype(splitter), belt, 0.5, { 8, -8 })
	icons.assign_icons_to_prototype_and_related_prototypes(target.name, target.type, layers)
end
