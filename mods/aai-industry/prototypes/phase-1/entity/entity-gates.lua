local util = require("data-util")


local derive = require("prototypes.derived-entity")
local stone = data.raw.gate["gate"]
stone.icon, stone.icons, stone.icon_size = "__aai-industry__/graphics/icons/stone-gate.png", nil, 64
local gate_path = "__base__/graphics/entity/gate/"
local stone_path = "__aai-industry__/graphics/entity/stone-gate/"
local concrete_path = "__aai-industry__/graphics/entity/concrete-gate/"
-- The donor keeps its identity. Isolate only structures that contain gate graphics.
for key, value in pairs(stone) do
  if type(value) == "table" and (key:find("animation", 1, true) or key == "wall_patch") then
    stone[key] = table.deepcopy(value)
    util.replace_filenames_recursive(stone[key], gate_path, stone_path)
  end
end

stone.fast_replaceable_group = data.raw.wall["stone-wall"].fast_replaceable_group
stone.max_health = data.raw.wall["stone-wall"].max_health
stone.next_upgrade = "concrete-gate"
stone.hide_resistances = false
stone.resistances = table.deepcopy(data.raw.wall["stone-wall"].resistances)


local concrete = derive(stone, "concrete-gate")
util.replace_filenames_recursive(concrete, stone_path, concrete_path)

concrete.max_health = data.raw.wall["concrete-wall"].max_health
concrete.next_upgrade = "steel-gate"
concrete.resistances = table.deepcopy(data.raw.wall["concrete-wall"].resistances)


local steel = derive(concrete, "steel-gate")
util.replace_filenames_recursive(steel, concrete_path, gate_path)

steel.max_health = data.raw.wall["steel-wall"].max_health
steel.next_upgrade = nil
for _, field in ipairs({"resistances", "attack_reaction", "mined_sound", "vehicle_impact_sound"}) do
  steel[field] = table.deepcopy(data.raw.wall["steel-wall"][field])
end


data:extend{concrete, steel}

-- todo: remnants (graphics already colored)
