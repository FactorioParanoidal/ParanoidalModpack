-- The route determines both the input type and the machine. A fluid and an
-- item with the same name must not borrow each other's order, icons or tint.
local routes = {
  water = {kind = "fluid", amount = 400, time = 5, result = "angels-water-void"},
  chemical = {kind = "fluid", amount = 100, time = 1, result = "angels-chemical-void"},
  bio = {kind = "item", amount = 1, time = 1, result = "angels-solid-compost"},
}
local function order(input)
  local groups = data.raw["item-subgroup"]
  local subgroup = groups[input.subgroup] or groups["angels-void"]
  local group = subgroup and data.raw["item-group"][subgroup.group]
  return ((group and group.order or "z") .. "-" .. (subgroup and subgroup.order or "z") .. "-" .. (input.order or "z")):sub(1, 200)
end
return function(api, icons, fallback)
  local function layered(output, input)
    local result = table.deepcopy(icons(output) or {{icon = fallback, icon_size = 32}})
    for _, original in ipairs(icons(input) or {}) do
      local layer, shift = table.deepcopy(original), original.shift or {}
      layer.scale = (original.scale or 32 / (original.icon_size or 64)) * 0.5
      layer.shift = {(shift[1] or shift.x or 0) * 0.5 - 8, (shift[2] or shift.y or 0) * 0.5 - 8}
      result[#result + 1] = layer
    end
    return result
  end
  local function build(name, route, amount)
    local spec = routes[route]
    if not spec or type(name) ~= "string" then return end
    local category = "angels-" .. route .. "-void"
    local id = category .. "-" .. name
    if data.raw.recipe[id] then return end
    local input, output = data.raw[spec.kind][name], data.raw.item[spec.result]
    if not input or not output then return end
    amount = amount or spec.amount
    if type(amount) ~= "number" or amount <= 0 then return end
    local fluid = spec.kind == "fluid"
    local product = {type = "item", name = spec.result, amount = 1}
    if fluid then
      -- The zero-chance marker supplies the void icon; there is no real yield.
      product.independent_probability = 0
    elseif amount < 1 then
      product.amount = 1 / amount
    end
    return {
      type = "recipe", name = id, categories = {category}, enabled = true,
      localised_name = {"recipe-name." .. category, input.localised_name and table.deepcopy(input.localised_name) or {spec.kind .. "-name." .. name}},
      hide_from_signal_gui = true, hide_from_player_crafting = angelsmods.trigger.enable_hide_void,
      energy_required = spec.time, ingredients = {{type = spec.kind, name = name, amount = math.max(1, amount)}},
      results = {product}, main_product = spec.result, always_show_made_in = true,
      allow_decomposition = false, allow_as_intermediate = false, hide_from_stats = false,
      crafting_machine_tint = fluid and api.get_fluid_recipe_tint(name) or nil,
      subgroup = category, order = order(input), icons = layered(output, input),
    }
  end
  function api.make_void(name, route, amount)
    local recipe = build(name, route, amount)
    if recipe then data:extend({recipe}) end
  end
  -- A batch is local to one caller and one phase. A material can legitimately
  -- be accepted by both the clarifier and the flare stack under different IDs.
  function api.make_void_batch(route, entries)
    local recipes, queued = {}, {}
    for _, entry in ipairs(entries) do
      local name, amount = entry, nil
      if type(entry) == "table" then name, amount = entry[1], entry[2] end
      if not queued[name] then
        local recipe = build(name, route, amount)
        if recipe then
          recipes[#recipes + 1] = recipe
          queued[name] = true
        end
      end
    end
    if #recipes > 0 then data:extend(recipes) end
  end
end
