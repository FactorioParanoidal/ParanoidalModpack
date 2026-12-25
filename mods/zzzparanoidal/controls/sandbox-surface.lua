-- The reserved prefix covers legacy installations and surface creation before
-- the lab has been registered. A renamed lab still belongs to the sandbox.
return function(surface)
	if surface.name:sub(1, 9) == "bpsb-lab-" then return true end
	local interface = remote.interfaces["blueprint-sandboxes"]
	return interface and interface.is_lab_surface
		and remote.call("blueprint-sandboxes", "is_lab_surface", surface.index) or false
end
