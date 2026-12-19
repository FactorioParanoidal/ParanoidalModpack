-- Legacy Extended Angels entry point. The current build handles tiers 1–4 in
-- early-fluid-compatibility-beta8; do not install a second outlet twice.
if not (mods.angelsrefining and mods.extendedangels) then return end

for tier = 3, 4 do
	local machine = data.raw["assembling-machine"]["angels-washing-plant-" .. tier]
	local boxes = machine and machine.fluid_boxes
	if boxes then
		local template, count = nil, 0
		for _, box in ipairs(boxes) do
			if box.production_type == "output" then template, count = box, count + 1 end
		end
		if count == 1 then
			local outlet = table.deepcopy(template)
			outlet.pipe_connections = {
				{ flow_direction = "output", position = { -2, -2 }, direction = defines.direction.west },
			}
			boxes[#boxes + 1] = outlet
		end
	end
end
