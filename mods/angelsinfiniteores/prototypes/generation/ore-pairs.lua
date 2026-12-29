-- Inputs to the installed resource builder, not registered prototypes. The
-- builder mutates each entry, so never reuse a colour or placement table.
local deposits = {}

function deposits.update(name, order, starting, density, regular_factor, starting_factor)
  angelsmods.functions.add_resource("update", {
    name = name, order = order,
    autoplace = {
      starting_area = starting, base_density = density,
      regular_rq_factor_multiplier = regular_factor, starting_rq_factor_multiplier = starting_factor,
    },
  })
end

-- The caller owns the parent, product and optional explicit core ID. In
-- particular Bob's prefixed parent is not the suffix of its core name.
function deposits.make(core, density, index)
  core.name = core.name or "infinite-" .. core.get
  core.order, core.type = "b", "item"
  core.infinite, core.glow = true, true
  core.var = core.var or core.sheet
  core.minimum, core.normal, core.maximum = angelsmods.ores.yield, 1500, 6000
  core.output_min, core.output_max = 1, 1
  core.output_probability = angelsmods.ores.loweryield
  core.autoplace = {
    starting_area = false, resource_index = index, base_density = density,
    regular_rq_factor_multiplier = 0.3, starting_rq_factor_multiplier = 0.5,
  }
  angelsmods.functions.add_resource("make", core)
end

function deposits.iron()
  return {
    sheet = 2, mining_time = 1,
    map_color = {r = 0.415, g = 0.525, b = 0.580}, tint = {r = 0.34, g = 0.42, b = 0.43},
  }
end

-- An optional deposit is detected by its resource, not by an item or a mod
-- flag. Read its mining data after queuing the parent, just as for Base.
function deposits.external(names, appearance, first_result)
  for _, name in pairs(names) do
    if data.raw.resource[name] ~= nil then
      deposits.update(name, "b-ab", true, 10, 1.10, 1.5)
      local parent = data.raw.resource[name]
      local mining = parent.minable
      local core = appearance()
      core.get, core.icon, core.icon_size = name, parent.icon, parent.icon_size
      core.acid_to_mine = mining.required_fluid or "sulfuric-acid"
      if first_result then
        local result = mining.results[1]
        core.output_name = result.name
        if core.output_name == nil then core.output_name = result[1] end
      else
        core.output_name = mining.result
      end
      deposits.make(core, 5)
    end
  end
end

return deposits
