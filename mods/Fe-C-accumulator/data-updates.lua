-- The pack's electricity prerequisite is independent and belongs to its late pass.
local technologies = data.raw.technology
local cell, gate = technologies['fe-c-accumulator'], technologies['bob-electricity']
if not (cell and gate) or gate.hidden or gate.enabled == false then return end
local prerequisites = cell.prerequisites or {}
for _, name in ipairs(prerequisites) do
  if name == gate.name then return end
end
prerequisites[#prerequisites + 1] = gate.name
cell.prerequisites = prerequisites
