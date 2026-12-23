-- From zzzcompability (Tias): remove Bob's obsolete sand/glass research before core tech patches.
assert(data.raw and data.raw.technology, "Ожидалось наличие data.raw.technology, но оно равно nil")
data.raw.technology["sand-processing"] = nil
data.raw.technology["glass-processing"] = nil

for name, tech in pairs(data.raw.technology) do
	if tech.prerequisites then
		bobmods.lib.tech.remove_prerequisite(name, "glass-processing")
		bobmods.lib.tech.remove_prerequisite(name, "sand-processing")
	end
end
