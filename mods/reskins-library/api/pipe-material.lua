-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md for license information.

---@alias PipeNamePrefix "aluminium"|"brass"|"bronze"|"ceramic"|"copper"|"copper-tungsten"|"nitinol"|"plastic"|"steel"|"stone"|"titanium"|"tungsten"
---@alias PipeMaterialType PipeNamePrefix|"aluminum"|"iron"|"angels-ceramic"|"angels-nitinol"|"angels-titanium"|"angels-tungsten"

---Icons and entity sprites use the same material spelling but different roots.
return function(category, folder, material)
	local root, group = "__reskins-bobs__", "logistics"
	if material == "iron" then
		root, group = "__reskins-library__", "common"
	elseif material:sub(1, 7) == "angels-" then
		root, group, material = "__reskins-angels__", "smelting", material:sub(8)
	elseif material == "aluminium" then
		material = "aluminum"
	end
	return root .. "/graphics/" .. category .. "/" .. group .. "/" .. folder .. "/" .. material
end
