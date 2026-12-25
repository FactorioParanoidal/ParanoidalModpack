local list = {
	require "scripts.quantum.modes.fractal",
	require "scripts.quantum.modes.tomograph",
	require "scripts.quantum.modes.interference",
	require "scripts.quantum.modes.radix",
	require "scripts.quantum.modes.loom",
	require "scripts.quantum.modes.timeline",
	require "scripts.quantum.modes.gravity",
	require "scripts.quantum.modes.resonance",
	require "scripts.quantum.modes.cartograph",
	require "scripts.quantum.modes.mosaic",
	require "scripts.quantum.modes.garden",
}

local by_id = {}
for i, mode in ipairs(list) do by_id[mode.id] = i end
return {list = list, by_id = by_id, default = list[1].id}
