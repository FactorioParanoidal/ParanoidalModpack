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

-- Keep legacy indices, saved IDs and the default. The optical surface is
-- created only when a player actually selects one of the new projections.
local function add(mode)
	mode.vector=true
	list[#list+1]=mode
end
local space=require 'scripts.quantum.vector.space'
local matter=require 'scripts.quantum.vector.matter'
local industry=require 'scripts.quantum.vector.industry'
add(space[1]); add(space[2]); add(matter[1]); add(industry[1]); add(industry[2]); add(matter[2])
for _,mode in ipairs(require 'scripts.quantum.vector.registers') do add(mode) end
for _,mode in ipairs(require 'scripts.quantum.vector.series') do add(mode) end
for _,mode in ipairs(require 'scripts.quantum.vector.maps') do add(mode) end
add(require 'scripts.quantum.vector.squares')

local by_id = {}
for i, mode in ipairs(list) do by_id[mode.id] = i end
return {list = list, by_id = by_id, default = list[1].id}
