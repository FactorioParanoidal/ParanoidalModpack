-- Declare fresh 2.1 bills and icon layers for each route. Recipe IDs, not the
-- relative position of a row in this file, are the contract with late OV edits.
local M = {}
local function icons(metal, clowns)
  local prefix = clowns and "__paranoidal-clowns__" or "__angelssmeltinggraphics__"
  local size = clowns and 32 or 64
  return {
    { icon = prefix .. "/graphics/icons/molten-" .. metal .. ".png", icon_size = size },
    {
      -- The original magnesium route deliberately uses the smaller badge crop.
      icon = "__angelsextended-remelting-fixed__/graphics/icons/remelting.png", icon_size = size,
      tint = { r = 0.8, g = 0.8, b = 0.8, a = 0.5 }, scale = 0.32, shift = { -12, -12 },
    },
  }
end

local function liquid(metal, amount)
  local prefix = metal == "magnesium" and "clowns-" or "angels-"
  return { type = "fluid", name = prefix .. "liquid-molten-" .. metal, amount = amount }
end

function M.remelt(metal, plate, amount, alloy_order)
  local clowns = metal == "magnesium"
  local output = liquid(metal, amount)
  -- Some conditional alloy families do not exist in every Angel configuration.
  -- Keep hidden materials: OV may still alias them or re-enable their smelting.
  if not data.raw.fluid[output.name] then return end
  data:extend({ {
    type = "recipe", name = "molten-" .. metal .. "-remelting", enabled = false,
    categories = { "angels-induction-smelting" }, energy_required = 6,
    subgroup = alloy_order and "angels-alloys-casting" or "angels-" .. metal .. "-casting",
    ingredients = { { type = "item", name = plate, amount = 4 } }, results = { output },
    icons = icons(metal, clowns), icon_size = clowns and 32 or 64, order = alloy_order or "a]",
  } })
end

-- Use explicit yields. Neither steel nor solder can be derived from a fixed
-- input ratio. Non-molten ingredients carry their full type and prototype ID.
function M.mix(metal, variant, order, amount, inputs)
  local output = liquid(metal, amount)
  if not data.raw.fluid[output.name] then return end
  local ingredients = {}
  for i, input in ipairs(inputs) do
    local row = input.type and table.deepcopy(input) or liquid(input[1], input[2])
    if row.type == "fluid" and not data.raw.fluid[row.name] then return end
    ingredients[i] = row
  end
  local suffix = variant and "-" .. variant or ""
  data:extend({ {
    type = "recipe", name = "molten-" .. metal .. "-alloy-mixing" .. suffix, enabled = false,
    categories = { "molten-alloy-mixing" }, energy_required = 4,
    subgroup = "aragas-" .. metal .. "-alloy-mixing", order = order,
    ingredients = ingredients, results = { output }, icons = icons(metal), icon_size = 64,
  } })
end
return M
