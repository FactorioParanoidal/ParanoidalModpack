-- Extended Angels adds a Bob technology disabled by Angels Smelting.
-- Remove only the agreed stale edges; preserve all other prerequisites.
local zinc = data.raw.technology["bob-zinc-processing"]
if zinc and not zinc.hidden and zinc.enabled ~= false then return end
for _, name in ipairs({
	"angels-bio-farm-3",
	"angels-water-washing-3",
	"angels-bio-refugium-fish-3",
}) do
	local technology = data.raw.technology[name]
	if technology and technology.prerequisites then
		bobmods.lib.tech.remove_prerequisite(name, "bob-zinc-processing")
	end
end
