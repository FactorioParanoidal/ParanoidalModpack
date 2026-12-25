-- From zzzcompability (Tias): remove Bob's obsolete sand/glass research before core tech patches.
assert(data.raw and data.raw.technology, "Ожидалось наличие data.raw.technology, но оно равно nil")
data.raw.technology["sand-processing"] = nil
data.raw.technology["glass-processing"] = nil

local private = require("__boblibrary__/private-list")
for _, tech in pairs(data.raw.technology) do
	local list = tech.prerequisites
	if list then
		for i = #list, 1, -1 do
			if list[i] == "glass-processing" or list[i] == "sand-processing" then
				if tech.prerequisites == list then tech.prerequisites = private(list) end
				table.remove(tech.prerequisites, i)
			end
		end
	end
end
