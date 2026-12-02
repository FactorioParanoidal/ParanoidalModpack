-- Barrel capacity and recipes; fuel is delegated at the original phase. Stack sizes belong to the service.
local C = mods["paranoidal-stack-sizes"] and require("__paranoidal-stack-sizes__/config")
local container_fuel = require("tweaks.custom.energy-port-containers")
local barrel_cap = C and C.categories["barrel-fill"] or 0
if C and barrel_cap <= 0 then return end
local energy_per_recipe, mult = 2, 10
if barrel_cap > 0 then
  if barrel_cap <= 500 then mult = math.ceil(500 / barrel_cap) else energy_per_recipe = math.floor(barrel_cap / 250) end
end


-- Recipe-driven: в 2.0 имя бочки != имени жидкости (angels-gas-ammonia -> ammonia-barrel),
-- поэтому наполнение/опустошение определяем по структуре рецепта, а не по имени.
-- Нормализация ингредиентов/результатов: long-form ({name=,amount=,type=}) и short-form ({name, count}).
local function rn(x) return x.name or x[1] end
local function ra(x) return x.amount or x[2] or 1 end
local function ra_set(x, v)
  local old = ra(x)
  if x.ignored_by_stats and old > 0 then x.ignored_by_stats = x.ignored_by_stats * (v / old) end
  if x.name then x.amount = v else x[2] = v end
end
local function is_empty_barrel(name)
  if C then return C.empty_barrels[name] end
  -- Recognize the original container prototypes without imposing a pack batch size.
  return name == "barrel" or name == "bob-gas-canister" or name == "bob-empty-canister"
end
local function is_filled_barrel(name)
  return name and tostring(name):match("%-barrel$") and not is_empty_barrel(name)
end

for _, r in pairs(data.raw.recipe) do
  if r.ingredients and r.results then
    local in_c, in_f, in_b, out_c, out_f, out_b
    for _, ing in pairs(r.ingredients) do
      local nm = rn(ing)
      if is_empty_barrel(nm) then in_c = ing
      elseif ing.type == "fluid" then in_f = ing
      elseif is_filled_barrel(nm) then in_b = ing end
    end
    for _, res in pairs(r.results) do
      local nm = rn(res)
      if is_empty_barrel(nm) then out_c = res
      elseif res.type == "fluid" then out_f = res
      elseif is_filled_barrel(nm) then out_b = res end
    end

    if in_c and in_f and out_b then          -- НАПОЛНЕНИЕ: контейнер + жидкость -> бочка
      if barrel_cap > 0 then
        r.energy_required = energy_per_recipe
        ra_set(in_c, ra(in_c) * mult)
        ra_set(in_f, barrel_cap * mult)
        ra_set(out_b, ra(out_b) * mult)
      end
      container_fuel.initialize_fill(data.raw, in_f, out_b)
    elseif barrel_cap > 0 and in_b and out_c and out_f then -- ОПУСТОШЕНИЕ: бочка -> контейнер + жидкость
      r.energy_required = energy_per_recipe
      ra_set(in_b, ra(in_b) * mult)
      ra_set(out_c, ra(out_c) * mult)
      ra_set(out_f, barrel_cap * mult)
    end
  end
end
