-------------------------------------------------------------------------------
-- GET ICON/ICONS FROM FLUID/ITEM ---------------------------------------------
-------------------------------------------------------------------------------
local void_icon = "__angelsrefininggraphics__/graphics/icons/void.png"
local function object_icons(object)
  if not object then return end
  if object.icons and object.icons[1] then return object.icons end
  if object.icon then
    local size = object.icon_size or 64
    return {{icon = object.icon, icon_size = size, scale = 32 / size}}
  end
end
local icon_sources = {"item", "fluid", "ammo", "capsule"}
local function get_icons(object_name)
  for _, kind in ipairs(icon_sources) do
    local icons = object_icons(data.raw[kind] and data.raw[kind][object_name])
    if icons then return icons end
  end
  -- Public sentinel: the molecule builder also accepts literal filenames.
  return void_icon
end
angelsmods.functions.get_object_icons = get_icons

function angelsmods.functions.add_icon_layer(icon_layers, layers_to_add, layer_shift, layer_scale)
  local result = type(icon_layers) == "string" and {{icon = icon_layers, icon_size = 32}} or table.deepcopy(icon_layers)
  local scale, offset = layer_scale or 1, layer_shift or {}
  local dx, dy = offset[1] or offset.x or 0, offset[2] or offset.y or 0
  if type(layers_to_add) == "string" then layers_to_add = {icon = layers_to_add, icon_size = 32} end
  if layers_to_add.icon then layers_to_add = {layers_to_add} end
  for _, original in ipairs(layers_to_add) do
    local layer, shift = table.deepcopy(original), original.shift or {}
    layer.scale = (original.scale or 1) * scale
    layer.shift = {(shift[1] or shift.x or 0) * scale + dx, (shift[2] or shift.y or 0) * scale + dy}
    result[#result + 1] = layer
  end
  return result
end

function angelsmods.functions.modify_icon_layers(icon_layers, layer_shift, layer_scale)
  return angelsmods.functions.add_icon_layer({}, icon_layers, layer_shift, layer_scale)
end

local function unify_tint(tint)
  -- allows tints to be defined as {255, 255, 255, 255}
  -- meaning doesn't need keys rgba (but assumes that order)
  -- doesn't need to be in range 0..1, but up to 255 as well
  if tint then
    local unified_tint = {}

    unified_tint.r = tint.r or tint[1] or 0
    unified_tint.g = tint.g or tint[2] or 0
    unified_tint.b = tint.b or tint[3] or 0

    if unified_tint.r > 1 or unified_tint.g > 1 or unified_tint.b > 1 then
      unified_tint.r = (unified_tint.r <= 255 and unified_tint.r or 255) / 255
      unified_tint.g = (unified_tint.g <= 255 and unified_tint.g or 255) / 255
      unified_tint.b = (unified_tint.b <= 255 and unified_tint.b or 255) / 255
    end

    unified_tint.a = tint.a or tint[4] or 1
    unified_tint.a = unified_tint.a > 1 and unified_tint.a / 255 or unified_tint.a

    return unified_tint
  else
    return nil
  end
end

local function clean_table(t)
  -- removes nil values from a table so it becomes a table without holes
  if type(t) ~= "table" then
    return t
  end
  -- Sparse numeric keys need not be returned in layer order by pairs().
  -- Retain the public in-place contract, including any non-numeric tail.
  local keys, tail = {}, {}
  for key in pairs(t) do
    local list = type(key) == "number" and keys or tail
    list[#list + 1] = key
  end
  table.sort(keys)
  local rows = {}
  for _, list in ipairs({keys, tail}) do
    for _, key in ipairs(list) do rows[#rows + 1], t[key] = t[key], nil end
  end
  for i, value in ipairs(rows) do t[i] = value end
  return t
end
angelsmods.functions.clean_ingredient_list = clean_table
angelsmods.functions.clean_localised_description = clean_table

function angelsmods.functions.add_number_icon_layer(icon_layers, number_tier, number_tint, outline_tint)
  -- adds a new layer to icon_layers to show the tier number (with a color)
  -- outline_tint is optional
  local icon_size_scale = 1
  local icon_size_shift = { 0, 0 }

  icon_layers = icon_layers or {}
  if #icon_layers == 0 then
    -- if the icon_layer is empty, we make sure it will be a full sized number after usage in the recipe functions
    icon_size_scale = 32 / 10.24
    icon_size_shift = { 11.5 * icon_size_scale, 12 * icon_size_scale }
  elseif type(icon_layers) == "string" then --to deal with errors passing the void icon as a string
    icon_layers = { { icon = icon_layers, icon_size = 32 } }
  elseif icon_layers[1].scale then
    icon_size_scale = (icon_layers[1].icon_size or 64) * icon_layers[1].scale / 32
  else
    icon_layers[1].scale = 32 / (icon_layers[1].icon_size or 64)
  end

  return angelsmods.functions.add_icon_layer(icon_layers, {
    {
      icon = "__angelsrefininggraphics__/graphics/icons/numerals/num-" .. number_tier .. "-outline.png",
      icon_size = 64,
      tint = unify_tint(outline_tint or { 0, 0, 0, 1 }),
      scale = 0.5 * icon_size_scale,
      shift = icon_size_shift,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/numerals/num-" .. number_tier .. ".png",
      icon_size = 64,
      tint = unify_tint(number_tint),
      scale = 0.5 * icon_size_scale,
      shift = icon_size_shift,
    },
  })
end

---
---Gets an `Animation` object configured to draw a vertical pipe shadow at the given `shift`,
---for a single tile.
---
---Conventional use is by non-pipe entities that have pipe connections, and need to dynamically
---draw a shadow at the connection point for a given rotation state, rather than bake the shadow
---into the entity's sprite.
---
---### Example
---```lua
----- Add a vertical pipe shadow in the north and south directions to the working_visualisations
----- field of an assembly machine prototype. The shadow will offset up 1 tile for north, and
----- down 1 tile for south, along the centerline of a 3 x 3 entity.
---local greenhouse = data.raw["assembling-machine"]["bob-greenhouse"]
---table.insert(greenhouse.working_visualisations, {
---    always_draw = true,
---    north_animation = _pipes.get_vertical_pipe_shadow({0, -1}),
---    south_animation = _pipes.get_vertical_pipe_shadow({0, 1}),
---)}
---```
---@param shift data.Vector
---@return data.Animation
---@nodiscard
function angelsmods.functions.get_vertical_pipe_shadow(shift)
  ---@type data.Animation
  local shadow_animation = {
    filename = "__angelsrefininggraphics__/graphics/entity/common/pipe-patches/vertical-pipe-shadow-patch.png",
    priority = "high",
    width = 128,
    height = 128,
    draw_as_shadow = true,
    shift = shift,
    scale = 0.5,
  }

  return shadow_animation
end

---
---Gets an `Animation` object configured to draw a horizontal pipe shadow at the given `shift`,
---for a single tile.
---
---Conventional use is by non-pipe entities that have pipe connections, and need to dynamically
---draw a shadow at the connection point for a given rotation state, rather than bake the shadow
---into the entity's sprite.
---
---### Example
---```lua
----- Add a horizontal pipe shadow in the north and south directions to the working_visualisations
----- field of an assembly machine prototype. The shadow will offset right 1 tile for east, and
----- left 1 tile for west, along the centerline of a 3 x 3 entity.
---local greenhouse = data.raw["assembling-machine"]["bob-greenhouse"]
---table.insert(greenhouse.working_visualisations, {
---    always_draw = true,
---    east_animation = _pipes.get_horizontal_pipe_shadow({1, 0}),
---    west_animation = _pipes.get_horizontal_pipe_shadow({-1, 0}),
---)}
---```
---@param shift data.Vector The shift to apply to the shadow. Typically whole-tile or half-tile increments.
---@nodiscard
function angelsmods.functions.get_horizontal_pipe_shadow(shift)
  ---@type data.Animation
  local shadow_animation = {
    filename = "__angelsrefininggraphics__/graphics/entity/common/pipe-patches/horizontal-pipe-shadow-patch.png",
    priority = "high",
    width = 128,
    height = 128,
    draw_as_shadow = true,
    shift = shift,
    scale = 0.5,
  }

  return shadow_animation
end

-------------------------------------------------------------------------------
-- ICON GENERATION ------------------------------------------------------------
-------------------------------------------------------------------------------
local icon_tints_table = {
  --Sourced from:
  --https://sciencenotes.org/molecule-atom-colors-cpk-colors/
  -- Sorted by periodic atomic number
  H = { { 255, 255, 255 }, { 243, 243, 243 }, { 242, 242, 242 } }, --Hydrogen
  Hd = { { 255, 255, 192 }, { 206, 206, 173 }, { 196, 196, 156 } }, --Deuterium
  Li = { { 204, 128, 255 } }, --Lithium
  C = { { 044, 044, 044 }, { 064, 064, 064 }, { 090, 090, 090 } }, --Carbon -- but darkened
  N = { { 048, 080, 248 }, { 045, 076, 175 }, { 038, 063, 150 } }, --Nitrogen
  O = { { 255, 013, 013 }, { 214, 012, 012 }, { 198, 011, 011 } }, --Oxygen
  F = { { 144, 224, 080 }, { 181, 208, 000 }, { 181, 208, 000 } }, --Fluorine
  Na = { { 171, 092, 242 } }, --Sodium
  Mg = { { 138, 255, 000 } }, --Magnesium
  Al = { { 191, 166, 166 } }, --Aluminium
  Si = { { 240, 200, 160 } }, --Silicon
  P = { { 255, 128, 000 } }, --Phosphorus
  S = { { 255, 255, 048 }, { 216, 196, 017 }, { 210, 187, 030 } }, --Sulfur
  Cl = { { 031, 240, 031 }, { 057, 211, 040 }, { 075, 195, 045 } }, --Chlorine
  K = { { 143, 064, 212 } }, --Potassium
  Ca = { { 061, 255, 000 } }, --Calcium
  Ti = { { 191, 194, 199 } }, --Titanium
  Cr = { { 138, 153, 199 } }, --Chrome
  Mn = { { 156, 122, 199 } }, --Manganese
  Fe = { { 224, 102, 051 } }, --Iron
  Co = { { 240, 144, 160 } }, --Cobalt
  Ni = { { 080, 208, 080 } }, --Nickel
  Cu = { { 200, 128, 051 } }, --Copper
  Zn = { { 125, 128, 176 } }, --Zinc
  Ag = { { 192, 192, 192 } }, --Silver
  Sn = { { 102, 128, 128 } }, --Tin
  Cs = { { 087, 023, 143 } }, --Cesium
  W = { { 033, 148, 214 } }, --Tungsten (Wolfram)
  Os = { { 038, 102, 150 } }, --Osmium
  Pt = { { 208, 208, 224 } }, --Platium
  Au = { { 255, 209, 035 } }, --Gold
  Hg = { { 184, 184, 208 } }, --Mercury
  Pb = { { 087, 089, 097 } }, --Lead
  Po = { { 171, 092, 000 } }, --Polonium
  Th = { { 000, 186, 255 } }, --Thorium
  Pa = { { 000, 161, 255 } }, --Protactinium
  U = { { 000, 143, 255 } }, --Uranium
  Np = { { 000, 128, 255 } }, --Neptunium
  Pu = { { 000, 107, 255 } }, --Plutonium
  Am = { { 084, 092, 242 } }, --Americium
  Cm = { { 120, 092, 227 } }, --Curium
  --fake/compicated/custom tints
  Tw = { { 243, 135, 000 } }, --Thermal water
  Oi = { { 069, 069, 069 }, { 054, 054, 054 }, { 036, 036, 036 } }, --Coal/Oil
  Xx = { { 041, 041, 180 } }, --Complex (really strange materials)
  Ws = { { 094, 114, 174 }, { 088, 104, 163 }, { 088, 101, 155 } }, --Water/Steam
  Sg = { { 255, 105, 180 } }, --Syngas
  Ng = { { 105, 135, 090 }, { 096, 122, 082 }, { 088, 113, 075 } }, --Natural Gas
  Cb = { { 015, 015, 015 } }, --Other Carbon Solids
  Ax = { { 241, 050, 238 } }, --Alien Stuffs
  Aw = { { 194, 227, 091 }, { 184, 239, 000 }, { 156, 207, 000 } }, --Alien Feed (gas/water)
  Oc = { { 044, 044, 044 }, { 140, 000, 000 }, { 140, 000, 000 } }, -- Carbon (oxides) darker for less contrast
}
--[[{ unused materials
  Ne = {{179, 227, 245}}, Ar = {{128, 209, 227}}, Sc = {{230, 230, 230}}, V  = {{166, 166, 171}}, Ga = {{194, 143, 143}}, Ge = {{102, 143, 143}}, As = {{189, 128, 227}}, Se = {{255, 161, 000}}, 
  Br = {{166, 041, 041}}, Kr = {{092, 184, 209}}, Rb = {{112, 046, 176}}, Sr = {{000, 255, 000}}, Y  = {{148, 255, 255}}, Zr = {{148, 224, 224}}, Nb = {{115, 194, 201}}, Mo = {{084, 181, 181}}, 
  Tc = {{059, 158, 158}}, Ru = {{036, 143, 143}}, Rh = {{010, 125, 140}}, Pd = {{000, 105, 133}}, Cd = {{255, 217, 143}}, In = {{166, 117, 115}}, Sb = {{158, 099, 181}}, Te = {{212, 122, 000}}, 
  I  = {{148, 000, 148}}, Xe = {{066, 158, 176}}, Ba = {{000, 201, 000}}, La = {{112, 212, 255}}, Ce = {{255, 255, 199}}, Pr = {{217, 255, 199}}, Nd = {{199, 255, 199}}, Pm = {{163, 255, 199}}, 
  Sm = {{143, 255, 199}}, Eu = {{097, 255, 199}}, Gd = {{069, 255, 199}}, Tb = {{048, 255, 199}}, Dy = {{031, 255, 199}}, Ho = {{000, 255, 156}}, Er = {{000, 230, 117}}, Tm = {{000, 212, 082}},  
  Yb = {{000, 191, 056}}, Lu = {{000, 171, 036}}, Hf = {{077, 194, 255}}, Ta = {{077, 166, 255}}, Re = {{038, 125, 171}}, Ir = {{023, 084, 135}}, Tl = {{166, 084, 077}}, Bi = {{158, 079, 181}}, 
  At = {{117, 079, 069}}, Rn = {{066, 130, 150}}, Fr = {{066, 000, 102}}, Ra = {{000, 125, 000}}, Ac = {{112, 171, 250}}, Bk = {{138, 079, 227}}, Cf = {{161, 054, 212}}, Es = {{179, 031, 212}}, 
  Fm = {{179, 031, 186}}, Md = {{179, 013, 166}}, No = {{189, 013, 135}}, Lr = {{199, 000, 102}}, Rf = {{204, 000, 089}}, Db = {{209, 000, 079}}, Sg = {{217, 000, 069}}, Bh = {{224, 000, 056}}, 
  Hs = {{230, 000, 046}}, Mt = {{235, 000, 038}}, }]]

local function get_molecule_codes(formula)
  -- Use the matched byte range, not the length of a round-tripped number.
  local codes, pos = {}, 1
  while pos <= #formula do
    local first, last, symbol, count = formula:find("(%u%l?)(%d*)", pos)
    if first ~= pos then
      error("Не удалось определить следующий код строки в '" .. formula:sub(pos) .. " исходного кода " .. formula
        .. "'. Пожалуйста, сообщите об этом команде разработчиков Angel's.")
    end
    codes[#codes + 1] = {form = symbol, amount = tonumber(count) or 1}
    pos = last + 1
  end
  return codes
end

local function molecule_badge(input, default_size)
  if not input then return end
  local layer = type(input) == "table" and table.deepcopy(input) or {icon = input}
  layer.icon = layer.icon or layer[1]
  if type(layer.icon) ~= "string" then layer.icon, layer.icon_size = void_icon, 32 end
  layer.icon_size = layer.icon_size or layer[2] or default_size
  layer.shift = layer.shift or layer[3] or {-10, -10}
  layer.scale = layer.scale or layer[4] or 15 / layer.icon_size
  layer.tint = layer.tint or layer[5]
  for i = 1, 5 do layer[i] = nil end
  return layer
end

local function molecule_tints(input)
  if type(input) == "string" then
    local codes = get_molecule_codes(input)
    local function shade(index)
      local code = codes[index] or codes[#codes]
      local palette = code and icon_tints_table[code.form]
      if palette then return unify_tint(palette[index] or palette[1]) end
    end
    return {top = shade(1), mid = shade(2), bot = shade(3)}
  end
  if type(input) ~= "table" then return {} end
  return {top = unify_tint(input.top or input[1]), mid = unify_tint(input.mid or input[2]), bot = unify_tint(input.bot or input[3])}
end

local function viscous_tints(input)
  if type(input) ~= "table" then return {} end
  local result = {
    top = unify_tint(input.top or input[1]), top_mask = unify_tint(input.top_mask or input[3]),
    bot_mask = unify_tint(input.bot_mask or input[4]),
  }
  local left, right = input.bot_left or input[2], input.bot_right or input[5]
  if left and right then
    result.bot_left, result.bot_right = unify_tint(left), unify_tint(right)
  else
    result.bot = unify_tint(left or right or input.bot)
  end
  return result
end

local function create_recipe_molecule_icons(molecules_icon, molecules_shift, molecules_scale)
  -- Compact into a new list: callers can reuse the same molecule table for
  -- the bottom and top rows and for more than one recipe.
  local inputs = {}
  for index, value in pairs(molecules_icon or {}) do inputs[index] = value end
  molecules_icon = {}
  for _, value in ipairs(clean_table(inputs)) do
    if type(value) == "table" then
      molecules_icon[#molecules_icon + 1] = table.deepcopy(value)
    else
      local icons = get_icons(value)
      molecules_icon[#molecules_icon + 1] = icons == void_icon and value or table.deepcopy(icons)
    end
  end
  molecules_shift = molecules_shift or { { -11.5, 12 }, { 11.5, 12 }, { 0, 12 } }
  molecules_scale = molecules_scale or (10.24 / 32) -- assume base 64 size, scaled by 0.5

  for molecule_index, molecule_icon in ipairs(molecules_icon) do
    if type(molecule_icon) ~= "table" then
      molecules_icon[molecule_index] = {
        {
          icon = molecule_icon,
          icon_size = 32,
        },
      }
    elseif type(molecule_icon[1]) ~= "table" then
      local mi = molecule_icon
      molecules_icon[molecule_index] = {
        {
          icon = mi.icon or mi[1] or nil,
          shift = mi.shift or mi[3] or nil,
          scale = mi.scale or mi[4] or nil,
          tint = mi.tint or mi[5] or nil,
          floating = mi.floating or nil,
        },
      }
      if molecules_icon[molecule_index][1].icon then
        molecules_icon[molecule_index][1].icon_size = mi.icon_size or mi[2] or 64
        if molecules_icon[molecule_index][1].icon_size ~= 32 then
          molecules_icon[molecule_index][1].scale = (molecules_icon[molecule_index][1].scale or 1)
            * 32
            / molecules_icon[molecule_index][1].icon_size
        end
      else
        --something is wrong here but we need to return something
        molecules_icon[molecule_index] = {
          {
            icon = "__angelsrefininggraphics__/graphics/icons/void.png",
            icon_size = 32,
          },
        }
      end
    else
      for molecule_icon_layer_index, molecule_icon_layer in pairs(molecule_icon) do
        if not molecule_icon_layer.icon_size then
          molecule_icon_layer.icon_size = 64
          molecule_icon_layer.scale = molecule_icon_layer.scale or 0.5
        end
      end
    end
    molecule_icon = molecules_icon[molecule_index]

    -- now shift this icon to its correct position
    local molecule_shift = molecules_shift[molecule_index] or { 0, 0 }
    for _, layer in pairs(molecule_icon) do
      local shift = layer.shift or {}
      layer.shift = {
        (shift[1] or shift.x or 0) * molecules_scale + (molecule_shift[1] or molecule_shift.x or 0),
        (shift[2] or shift.y or 0) * molecules_scale + (molecule_shift[2] or molecule_shift.y or 0),
      }
      layer.scale = (layer.scale or 1) * molecules_scale
    end
    molecules_icon[molecule_index] = clean_table(molecule_icon)
  end
  return molecules_icon
end

-- CREATE GAS FLUID ICONS (NOT FOR RECIPES)
function angelsmods.functions.create_gas_fluid_icon(molecule_icon, tints)
  molecule_icon = molecule_badge(molecule_icon, 32)
  tints = molecule_tints(tints)

  return {
    {
      -- base layer required for background shadow
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-item-base.png",
      icon_size = 596,
      scale = 32 / 596,
      tint = { r = 0.25, g = 0.25, b = 0.25, a = 0.7 },
      shift = not molecule_icon and { -3.5, 0 } or nil,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-item-top.png",
      icon_size = 596,
      scale = 32 / 596,
      tint = tints.top,
      shift = not molecule_icon and { -3.5, 0 } or nil,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-item-mid.png",
      icon_size = 596,
      scale = 32 / 596,
      tint = tints.mid,
      shift = not molecule_icon and { -3.5, 0 } or nil,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-item-bot.png",
      icon_size = 596,
      scale = 32 / 596,
      tint = tints.bot,
      shift = not molecule_icon and { -3.5, 0 } or nil,
    },
    molecule_icon,
  }
end

-- CREATE GAS RECIPE ICONS (NOT FOR FLUIDS)
function angelsmods.functions.create_gas_recipe_icon(bot_molecules_icon, tints, top_molecules_icon)
  -- bot_molecules_icon and top_molecules_icon is a table of molecule_icon, which can be a string
  -- (assumes icon_size 64) or be a table with size defined
  bot_molecules_icon = create_recipe_molecule_icons(bot_molecules_icon, { { -11.5, 12 }, { 11.5, 12 }, { 0, 12 } })
  top_molecules_icon = create_recipe_molecule_icons(top_molecules_icon, { { -11.5, -12 }, { 11.5, -12 }, { 0, -12 } })

  tints = molecule_tints(tints)
  local recipe_icons = {
    {
      -- base layer required for background shadow
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-recipe-base.png",
      icon_size = 750,
      scale = 32 / 750,
      tint = { r = 0.25, g = 0.25, b = 0.25, a = 0.7 },
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-recipe-top.png",
      icon_size = 750,
      scale = 32 / 750,
      tint = tints.top,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-recipe-mid.png",
      icon_size = 750,
      scale = 32 / 750,
      tint = tints.mid,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-recipe-bot.png",
      icon_size = 750,
      scale = 32 / 750,
      tint = tints.bot,
    },
  }
  for _, bot_molecule_icon in pairs(bot_molecules_icon) do
    for _, bot_molecule_icon_layer in pairs(bot_molecule_icon) do
      table.insert(recipe_icons, bot_molecule_icon_layer)
    end
  end
  for _, top_molecule_icon in pairs(top_molecules_icon) do
    for _, top_molecule_icon_layer in pairs(top_molecule_icon) do
      table.insert(recipe_icons, top_molecule_icon_layer)
    end
  end
  return recipe_icons
end

-- CREATE GAS TECH ICONS
function angelsmods.functions.create_gas_tech_icon(tints)
  tints = molecule_tints(tints)

  return {
    {
      -- base layer required for background shadow
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-tech-base.png",
      icon_size = 604,
      scale = 32 / 604,
      tint = { r = 0.25, g = 0.25, b = 0.25, a = 0.7 },
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-tech-top.png",
      icon_size = 604,
      scale = 32 / 604,
      tint = tints.top,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-tech-mid.png",
      icon_size = 604,
      scale = 32 / 604,
      tint = tints.mid,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-gas/gas-tech-bot.png",
      icon_size = 604,
      scale = 32 / 604,
      tint = tints.bot,
    },
  }
end

-- CREATE LIQUID FLUID ICONS (NOT FOR RECIPES)
function angelsmods.functions.create_liquid_fluid_icon(molecule_icon, tints)
  molecule_icon = molecule_badge(molecule_icon, 64)
  tints = molecule_tints(tints)

  return {
    {
      -- base layer required for background shadow
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-item-base.png",
      icon_size = 330,
      scale = 32 / 330,
      tint = { r = 0.25, g = 0.25, b = 0.25, a = 0.7 },
      shift = molecule_icon and { 3.5, 0 } or nil,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-item-top.png",
      icon_size = 330,
      scale = 32 / 330,
      tint = tints.top,
      shift = molecule_icon and { 3.5, 0 } or nil,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-item-mid.png",
      icon_size = 330,
      scale = 32 / 330,
      tint = tints.mid,
      shift = molecule_icon and { 3.5, 0 } or nil,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-item-bot.png",
      icon_size = 330,
      scale = 32 / 330,
      tint = tints.bot,
      shift = molecule_icon and { 3.5, 0 } or nil,
    },
    molecule_icon,
  }
end

-- CREATE LIQUID RECIPE ICONS (NOT FOR FLUIDS)
function angelsmods.functions.create_liquid_recipe_icon(bot_molecules_icon, tints, top_molecules_icon)
  -- bot_molecules_icon and top_molecules_icon is a table of molecule_icon, which can be a string
  -- (assumes icon_size 64) or be a table with size defined
  bot_molecules_icon = create_recipe_molecule_icons(bot_molecules_icon, { { -11.5, 12 }, { 11.5, 12 }, { 0, 12 } })
  top_molecules_icon = create_recipe_molecule_icons(top_molecules_icon, { { -11.5, -12 }, { 11.5, -12 }, { 0, -12 } })

  tints = molecule_tints(tints)
  local recipe_icons = {
    {
      -- base layer required for background shadow
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-base.png",
      icon_size = 600,
      scale = 32 / 600,
      tint = { r = 0.25, g = 0.25, b = 0.25, a = 0.7 },
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-top.png",
      icon_size = 600,
      scale = 32 / 600,
      tint = tints.top,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-mid.png",
      icon_size = 600,
      scale = 32 / 600,
      tint = tints.mid,
    },
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-recipe-bot.png",
      icon_size = 600,
      scale = 32 / 600,
      tint = tints.bot,
    },
  }
  for _, bot_molecule_icon in pairs(bot_molecules_icon) do
    for _, bot_molecule_icon_layer in pairs(bot_molecule_icon) do
      table.insert(recipe_icons, bot_molecule_icon_layer)
    end
  end
  for _, top_molecule_icon in pairs(top_molecules_icon) do
    for _, top_molecule_icon_layer in pairs(top_molecule_icon) do
      table.insert(recipe_icons, top_molecule_icon_layer)
    end
  end
  return recipe_icons
end

-- CREATE VISCOUS LIQUID FLUID ICONS (NOT FOR RECIPES)
function angelsmods.functions.create_viscous_liquid_fluid_icon(molecule_icon, tints, disable_shift)
  molecule_icon = molecule_badge(molecule_icon, 64)
  tints = viscous_tints(tints)

  return clean_table({
    (tints.bot or tints.bot_left or tints.bot_right or tints.bot_mask) and {
      -- base layer required for background shadow
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-viscous-item-base.png",
      icon_size = 256,
      scale = 32 / 256,
      tint = { r = 0.25, g = 0.25, b = 0.25, a = 0.7 },
      shift = (molecule_icon and not disable_shift) and { 3.5, 0 } or nil,
    } or nil,
    tints.bot and {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-viscous-item-bot.png",
      icon_size = 256,
      scale = 32 / 256,
      tint = tints.bot,
      shift = (molecule_icon and not disable_shift) and { 3.5, 0 } or nil,
    } or nil,
    tints.bot_left and {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-viscous-item-bot-left.png",
      icon_size = 256,
      scale = 32 / 256,
      tint = tints.bot_left,
      shift = (molecule_icon and not disable_shift) and { 3.5, 0 } or nil,
    } or nil,
    tints.bot_left and {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-viscous-item-bot-right.png",
      icon_size = 256,
      scale = 32 / 256,
      tint = tints.bot_right,
      shift = (molecule_icon and not disable_shift) and { 3.5, 0 } or nil,
    } or nil,
    tints.bot_mask and {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-viscous-item-bot-mask.png",
      icon_size = 256,
      scale = 32 / 256,
      tint = tints.bot_mask,
      shift = (molecule_icon and not disable_shift) and { 3.5, 0 } or nil,
    } or nil,
    {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-viscous-item-top.png",
      icon_size = 256,
      scale = 32 / 256,
      tint = tints.top,
      shift = (molecule_icon and not disable_shift) and { 3.5, 0 } or nil,
    },
    tints.top_mask and {
      icon = "__angelsrefininggraphics__/graphics/icons/angels-liquid/liquid-viscous-item-top-mask.png",
      icon_size = 256,
      scale = 32 / 256,
      tint = tints.top_mask,
      shift = (molecule_icon and not disable_shift) and { 3.5, 0 } or nil,
    } or nil,
    molecule_icon,
  })
end

-- CREATE VISCOUS LIQUID RECIPE ICONS (NOT FOR FLUIDS)
function angelsmods.functions.create_viscous_liquid_recipe_icon(bot_molecules_icon, tints, top_molecules_icon)
  -- bot_molecules_icon and top_molecules_icon is a table of molecule_icon, which can be a string
  -- (assumes icon_size 64) or be a table with size defined
  bot_molecules_icon = create_recipe_molecule_icons(bot_molecules_icon, { { -11.5, 12 }, { 11.5, 12 }, { 0, 12 } })
  top_molecules_icon = create_recipe_molecule_icons(top_molecules_icon, { { -11.5, -12 }, { 11.5, -12 }, { 0, -12 } })

  -- Compact optional layers before appending badges; # on a sparse array
  -- can select a hole in the middle and overwrite a later mask.
  local recipe_icons = angelsmods.functions.create_viscous_liquid_fluid_icon(nil, tints, true)
  for _, bot_molecule_icon in pairs(bot_molecules_icon) do
    for _, bot_molecule_icon_layer in pairs(bot_molecule_icon) do
      table.insert(recipe_icons, bot_molecule_icon_layer)
    end
  end
  for _, top_molecule_icon in pairs(top_molecules_icon) do
    for _, top_molecule_icon_layer in pairs(top_molecule_icon) do
      table.insert(recipe_icons, top_molecule_icon_layer)
    end
  end
  return clean_table(recipe_icons)
end

-- CREATE VISCOUS LIQUID FILTERING RECIPE ICONS (NOT FOR FLUIDS)
function angelsmods.functions.create_viscous_liquid_filtering_recipe_icon(
  filter_type,
  tints,
  bot_molecules_icon,
  top_molecules_icon
)
  -- bot_molecules_icon and top_molecules_icon is a table of molecule_icon, which can be a string
  -- (assumes icon_size 64) or be a table with size defined
  bot_molecules_icon = create_recipe_molecule_icons(bot_molecules_icon, { { -11.5, 12 }, { 11.5, 12 }, { 0, 12 } })
  top_molecules_icon = create_recipe_molecule_icons(top_molecules_icon, { { -11.5, -12 }, { 11.5, -12 }, { 0, -12 } })

  -- filter_type is a string, can be "coal" or "ceramic"
  local valid_filter_type = {
    ["coal"] = true,
    ["ceramic"] = true,
  }
  filter_type = valid_filter_type[filter_type] and filter_type or "coal"

  local viscous_liquid_fluid_icon = angelsmods.functions.create_viscous_liquid_fluid_icon(nil, tints)

  local recipe_icons = {
    viscous_liquid_fluid_icon[1], -- base layer required for background shadow
    {
      icon = string.format("__angelsrefininggraphics__/graphics/icons/filter-%s.png", filter_type),
      icon_size = 32,
      scale = 0.85,
    },
  }
  viscous_liquid_fluid_icon[1] = nil
  viscous_liquid_fluid_icon = clean_table(viscous_liquid_fluid_icon)
  for _, viscous_liquid_fluid_icon_layer in pairs(viscous_liquid_fluid_icon) do
    table.insert(recipe_icons, viscous_liquid_fluid_icon_layer)
  end
  table.insert(recipe_icons, {
    icon = string.format("__angelsrefininggraphics__/graphics/icons/angels-liquid/filter-%s-front.png", filter_type),
    icon_size = 32,
    scale = 0.85,
  })
  for _, bot_molecule_icon in pairs(bot_molecules_icon) do
    for _, bot_molecule_icon_layer in pairs(bot_molecule_icon) do
      table.insert(recipe_icons, bot_molecule_icon_layer)
    end
  end
  for _, top_molecule_icon in pairs(top_molecules_icon) do
    for _, top_molecule_icon_layer in pairs(top_molecule_icon) do
      table.insert(recipe_icons, top_molecule_icon_layer)
    end
  end
  return clean_table(recipe_icons)
end

-- CREATE SOLID RECIPE ICONS (NOT FOR ICONS)
function angelsmods.functions.create_solid_recipe_icon(bot_molecules_icon, solid_item_name, top_molecules_icon)
  -- bot_molecules_icon and top_molecules_icon is a table of molecule_icon, which can be a string
  -- (assumes icon_size 64) or be a table with size defined
  bot_molecules_icon = create_recipe_molecule_icons(bot_molecules_icon, { { -11.5, 12 }, { 11.5, 12 }, { 0, 12 } })
  top_molecules_icon = create_recipe_molecule_icons(top_molecules_icon, { { -11.5, -12 }, { 11.5, -12 }, { 0, -12 } })

  local icons = get_icons(solid_item_name)
  local recipe_icons = icons == void_icon and {{icon = void_icon, icon_size = 32}} or table.deepcopy(icons)

  for _, bot_molecule_icon in pairs(bot_molecules_icon) do
    for _, bot_molecule_icon_layer in pairs(bot_molecule_icon) do
      table.insert(recipe_icons, bot_molecule_icon_layer)
    end
  end
  for _, top_molecule_icon in pairs(top_molecules_icon) do
    for _, top_molecule_icon_layer in pairs(top_molecule_icon) do
      table.insert(recipe_icons, top_molecule_icon_layer)
    end
  end
  return recipe_icons
end

local function recipe_tint(color, alpha, keep_alpha)
  if not color then return end
  local tint = unify_tint(color)
  if not keep_alpha or (color.a == nil and color[4] == nil) then tint.a = alpha end
  return tint
end

function angelsmods.functions.get_fluid_recipe_tint(fluid_name)
  local fluid = data.raw.fluid[fluid_name]
  if fluid then
    return {primary = recipe_tint(fluid.base_color, 185 / 255), secondary = recipe_tint(fluid.flow_color, 185 / 255)}
  end
end

local tint_keys = {"primary", "secondary", "tertiary", "quaternary"}
function angelsmods.functions.get_recipe_tints(layers, opacity)
  -- Keep gaps between layers. Normalise array and named colours on a private
  -- table, never writing opacity back to a shared ore or fluid palette.
  local tints = {}
  local alpha = opacity or 185 / 255
  if alpha > 1 then alpha = alpha / 255 end
  for index, key in ipairs(tint_keys) do
    local source = layers[index]
    if type(source) == "table" then
      tints[key] = recipe_tint(source, alpha)
    elseif type(source) == "string" then
      local fluid = data.raw.fluid[source]
      if fluid then tints[key] = recipe_tint(fluid.base_color, alpha, true) end
    end
  end
  return tints
end

--COMPARES ARGUMENT (ARG) AGAINST A TABLE (EXCEP), RETURNS FALSE IF ARG == EXCEP ELSE TRUE
function angelsmods.functions.check_exception(arg, excep)
  for _, exception in pairs(excep) do
    if exception == arg then
      return false
    end
  end
  return true
end
-------------------------------------------------------------------------------
-- FLUID FLOW AND RECIPE COLOUR FUNCTIONS -------------------------------------
-------------------------------------------------------------------------------
--the following functions were gratefully donated by @Maxreader on Discord
-- The only caller supplies a normalised RGB table, not text or byte values.
local function RGBtoHSV(color)
  local r, g, b = color.r, color.g, color.b
  local max = math.max(r, g, b)
  local min = math.min(r, g, b)
  local range = max - min
  local h
  if range == 0 then
    h = 0
  elseif max == r then
    h = (g - b) / range * 60
  elseif max == g then
    h = (2 + (b - r) / range) * 60
  elseif max == b then
    h = (4 + (r - g) / range) * 60
  end
  if h < 0 then
    h = h + 360
  end
  local v = max
  local s = max == 0 and 0 or range / max
  return {
    h = h,
    s = s,
    v = v,
    a = color.a or 1,
  }
end

local function HSVtoRGB(color)
  local h, s, v = color.h, color.s, color.v
  local function f(n)
    local k = (n + h / 60) % 6
    return v - v * s * math.max(math.min(k, 4 - k, 1), 0)
  end
  return {
    r = f(5),
    g = f(3),
    b = f(1),
    a = color.a or 1,
  }
end

local function blend(codes)
  if #codes == 2 then
    local carbon, hydrogen = codes[1], codes[2]
    if carbon.form == "H" then carbon, hydrogen = hydrogen, carbon end
    if carbon.form == "C" and hydrogen.form == "H" and carbon.amount > 0 then
      local ratio = (hydrogen.amount / 12) / (carbon.amount / 8)
      local intensity = ((ratio / 4) ^ 2.2) / 0.41
      local value = 1 / (1 + 2 ^ (-20 * (intensity - 0.25)))
      return {r = value, g = value, b = value}
    end
  end
  local r, g, b, total = 0, 0, 0, 0
  for i, code in ipairs(codes) do
    local palette = icon_tints_table[code.form]
    -- Fluid shading uses the final swatch in its corresponding slot and
    -- the primary swatch elsewhere. Icon layering has a separate palette.
    local color = palette and (i == #palette and palette[i] or palette[1])
    local weight = code.amount * (color and color[4] or 1)
    if color then
      r = r + (color[1] / 255) ^ 2 * weight
      g = g + (color[2] / 255) ^ 2 * weight
      b = b + (color[3] / 255) ^ 2 * weight
    end
    total = total + weight
  end
  if total == 0 then return {r = 0, g = 0, b = 0, a = 1} end
  local hsv = RGBtoHSV({r = math.sqrt(r / total), g = math.sqrt(g / total), b = math.sqrt(b / total)})
  hsv.v = 0.8 * hsv.v
  hsv.s = 1 - 0.60 * (1 - hsv.s)
  return HSVtoRGB(hsv)
end

function angelsmods.functions.fluid_color(formula)
  return blend(get_molecule_codes(formula))
end

function angelsmods.functions.flow_color(formula)
  local codes, amount = get_molecule_codes(formula), 0
  for _, code in ipairs(codes) do amount = amount + code.amount end
  codes[#codes + 1] = {form = "H", amount = amount * 6}
  return blend(codes)
end

-------------------------------------------------------------------------------
-- ADDS A TECH TO IGNORE FOR THE TECH MOD -------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.add_exception(to_add)
  if --type(to_add) == string and
    angelsmods.industries and angelsmods.industries.tech_exceptions
  then
    table.insert(angelsmods.industries.tech_exceptions, to_add)
  end
end

-------------------------------------------------------------------------------
-- PRODUCTIVITY RESTRICTION ---------------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.allow_productivity(recipe_name)
  local recipe = data.raw.recipe[recipe_name]
  if recipe then
    recipe.allow_productivity = true
  end
end

function angelsmods.functions.remove_productivity(recipe_name)
  local recipe = data.raw.recipe[recipe_name]
  if recipe then
    recipe.allow_productivity = nil
  end
end

function angelsmods.functions.allow_bio_productivity(entity_name)
  if data.raw["assembling-machine"][entity_name] then
    angelsmods.refining.productivity_exception[entity_name] = true
  end
end

function angelsmods.functions.remove_bio_productivity(entity_name)
  angelsmods.refining.productivity_exception[entity_name] = nil
end

-------------------------------------------------------------------------------
-- OVERRIDES STACK SET CONDITION FOR LIST OF ITEMS ----------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.override_item_conditions(override)
  -- Preserve the public compatibility API without mutating prototypes before finalization.
  local requests = require("__paranoidal-stack-sizes__/requests")
  for _, name in pairs(override.list) do
    requests.minimum("item", name, override.value, "angels-external-minimum")
  end
end

-------------------------------------------------------------------------------
-- MODIFY FLAGS ---------------------------------------------------------------
-------------------------------------------------------------------------------
local building_types = {
  "assembling-machine",
  "furnace",
  "mining-drill",
  "lab",
  "offshore-pump",
  "pump",
  "pipe",
  "pipe-to-ground",
  "rocket-silo",
  "radar",
  "beacon",
  "boiler",
  "generator",
  "solar-panel",
  "accumulator",
  "reactor",
  "heat-pipe",
  "electric-pole",
  "wall",
  "gate",
  "container",
  "storage-tank",
  "valve",
}

function angelsmods.functions.add_flag(entity, flag) -- Adds a flag to an item/fluid (may be a table containing a list of items/fluids)
  if type(entity) == "table" then
    for _, ent in pairs(entity) do
      angelsmods.functions.add_flag(ent, flag)
    end
    return
  end
  if type(flag) == "table" then
    for _, f in pairs(flag) do
      angelsmods.functions.add_flag(entity, f)
    end
    return
  end

  for _, kind in ipairs({ "item", "tool", "item-with-entity-data", "fluid" }) do
    local prototype = data.raw[kind] and data.raw[kind][entity]
    if prototype then
      local found = false
      for _, current in ipairs(prototype.flags or {}) do if current == flag then found = true; break end end
      if not found then
        local flags = table.deepcopy(prototype.flags or {})
        flags[#flags + 1] = flag
        prototype.flags = flags
      end
    end
  end
end

function angelsmods.functions.remove_flag(entity, flag_to_remove) -- Removes a flag to an item/fluid (may be a table containing a list of items/fluids)
  if type(entity) == "table" then
    for _, ent in pairs(entity) do
      angelsmods.functions.remove_flag(ent, flag_to_remove)
    end
    return
  end
  if type(flag_to_remove) == "table" then
    for _, f in pairs(flag_to_remove) do
      angelsmods.functions.remove_flag(entity, f)
    end
    return
  end

  for _, kind in ipairs({ "item", "tool", "item-with-entity-data", "fluid" }) do
    local prototype = data.raw[kind] and data.raw[kind][entity]
    if prototype and prototype.flags then
      local flags = {}
      for _, flag in ipairs(prototype.flags) do
        if flag ~= flag_to_remove then flags[#flags + 1] = flag end
      end
      if #flags ~= #prototype.flags then prototype.flags = flags end
    end
  end
end

-------------------------------------------------------------------------------
-- HIDE / UNHIDE --------------------------------------------------------------
-------------------------------------------------------------------------------
-- A fluid alias need not retire an unrelated item of the same name.
function angelsmods.functions.hide_fluid(name)
  local fluid = data.raw.fluid[name]
  if not fluid then return end
  fluid.hidden = true
  angelsmods.functions.disable_barreling_recipes(name)
  angelsmods.functions.OV.disable_recipe({"void-" .. name, "angels-water-void-" .. name, "angels-chemical-void-" .. name})
end

function angelsmods.functions.hide(entity)
  if type(entity) == "table" then
    for _, ent in pairs(entity) do
      angelsmods.functions.hide(ent)
    end
    return
  end

  for _, type in pairs({ "item", "tool", "item-with-entity-data", "fluid" }) do --list of things to hide
    local to_add = data.raw[type] and data.raw[type][entity]
    if to_add then
      if type == "fluid" then angelsmods.functions.hide_fluid(entity) else to_add.hidden = true end

      -- hide actual (building) entity if not not just an item
      if to_add.place_result == entity then
        for _, type in pairs(building_types) do
          to_add = data.raw[type] and data.raw[type][entity] -- entity-types...
          if to_add and not to_add.autoplace then -- do not hide entities that are autoplaced (required for editor mode)
            to_add.hidden = true
            -- also have to make sure next_upgrade is not set to this (hidden) entity
            if to_add.fast_replaceable_group then
              for _, type in pairs(building_types) do
                for _, entity in pairs(data.raw[type] or {}) do
                  if
                    entity.fast_replaceable_group == to_add.fast_replaceable_group
                    and entity.next_upgrade == to_add.name
                  then
                    entity.next_upgrade = to_add.next_upgrade ~= entity.name and to_add.next_upgrade or nil
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end

function angelsmods.functions.unhide(entity)
  if type(entity) == "table" then
    for _, ent in pairs(entity) do
      angelsmods.functions.unhide(ent)
    end
    return
  end

  for _, type in pairs({ "item", "tool", "item-with-entity-data", "fluid" }) do
    local to_remove = data.raw[type] and data.raw[type][entity]
    if to_remove then
      to_remove.hidden = false
      -- THIS DOES NOT RE-ENABLE THE BARRELING RECIPES FOR THIS FLUID!

      -- actual entity if not not just an item
      if to_remove.place_result == entity then
        for _, type in pairs(building_types) do
          to_remove = data.raw[type] and data.raw[type][entity] --entity-types...
          if to_remove then
            to_remove.hidden = false
          end
        end
      end
    end
  end
end

-------------------------------------------------------------------------------
-- MODIFY LOCATION ------------------------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.move_item(i_name, i_subgroup, i_order, i_type)
  i_type = i_type or "item"

  local i = data.raw[i_type] and data.raw[i_type][i_name] or {}
  i.subgroup = i_subgroup or i.subgroup
  i.order = i_order or i.order
end

-------------------------------------------------------------------------------
-- MODIFY BARRELING RECIPES ---------------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.disable_barreling_recipes(fluid_to_disable)
  local full = fluid_to_disable .. "-barrel"
  local ov = angelsmods.functions.OV
  ov.disable_recipe({full, "empty-" .. full})
  if data.raw.recipe["fill-" .. full] then ov.disable_recipe("fill-" .. full) end
  if data.raw.item[full] then data.raw.item[full].hidden = true end
end

function angelsmods.functions.modify_barreling_icon()
  for name, fluid in pairs(data.raw.fluid) do
    local item = data.raw.item[name .. "-barrel"]
    if item and item.icons and item.subgroup then
      if fluid.icons then
        item.icons = util.combine_icons(table.deepcopy(item.icons), table.deepcopy(fluid.icons), {scale = 0.5, shift = {0, 5}}, 64)
      elseif fluid.icon then
        local size, layers = fluid.icon_size or 64, table.deepcopy(item.icons)
        layers[#layers + 1] = {icon = fluid.icon, icon_size = size, shift = {0, 5}, scale = 16 / size}
        item.icons = layers
      end
    end
  end
end

-- Factorio 2.1: RecipePrototype::category and additional_categories were merged into categories
-- (default {"crafting"}). categories[1] keeps the meaning of the 2.0 main category, the other entries
-- are the 2.0 additional categories.
function angelsmods.functions.get_recipe_category(recipe) -- recipe table; the main category
  return recipe.categories and recipe.categories[1] or "crafting"
end

function angelsmods.functions.set_recipe_category(recipe, category) -- recipe table; keeps the additional ones
  local list, seen = {category}, {[category] = true}
  for i, other in ipairs(recipe.categories or {}) do
    if i > 1 and not seen[other] then list[#list + 1], seen[other] = other, true end
  end
  recipe.categories = list
end

-- A filled package is a traded item. Count it on both legs; the empty
-- container and recirculated fluid retain their own statistics exclusions.
local function package_index(rows, full)
  local index
  for i, row in ipairs(rows or {}) do
    if (row.type or "item") == "item" and (row.name or row[1]) == full then
      if index then return end
      index = i
    end
  end
  return index
end
local function count_package(recipe, field, index)
  if recipe[field][index].ignored_by_stats == nil then return end
  local rows = table.deepcopy(recipe[field])
  rows[index].ignored_by_stats = nil
  recipe[field] = rows
end

-- A Base fill and a Bob fill can coexist. Match the package on the correct
-- side rather than confusing an unrelated recipe with the same spelling.
local function barrel_routes(full, visit)
  local recipes = data.raw.recipe
  local empty = recipes["empty-" .. full]
  local used = package_index(empty and empty.ingredients, full)
  local paired = false
  for _, name in ipairs({full, "fill-" .. full}) do
    local fill = recipes[name]
    local made = package_index(fill and fill.results, full)
    if made then
      visit(fill, true, made, used ~= nil)
      paired = true
    end
  end
  if used then visit(empty, false, used, paired) end
end
angelsmods.functions.barrel_routes = barrel_routes

local function configure_barrel(recipe, filling, index, paired)
  if angelsmods.trigger.enable_auto_barreling then
    recipe.hidden = true
    angelsmods.functions.set_recipe_category(recipe, "angels-barreling-pump")
  end
  if paired then count_package(recipe, filling and "results" or "ingredients", index) end
  if filling then recipe.hide_from_signal_gui = true end
end

function angelsmods.functions.modify_barreling_recipes()
  angelsmods.functions.modify_barreling_icon()
  for name in pairs(data.raw.fluid) do
    local full = name .. "-barrel"
    if data.raw.item[full] then barrel_routes(full, configure_barrel) end
  end
end

function angelsmods.functions.create_barreling_fluid_subgroup(fluids_to_move)
  local groups = data.raw["item-group"]
  local subgroups = data.raw["item-subgroup"]

  local items = data.raw.item
  local recipes = data.raw.recipe

  if not fluids_to_move or not next(fluids_to_move) then fluids_to_move = data.raw.fluid end

  for key, entry in pairs(fluids_to_move) do
    local fn = type(entry) == "table" and entry.name or type(entry) == "string" and entry or key
    local fd = data.raw.fluid[fn]
    local barrel = fd and items[fn .. "-barrel"]

    if barrel then
      local recipe = recipes[fn]
      local subgroup_name
      if barrel.subgroup and barrel.subgroup ~= "barrel" then
        subgroup_name = barrel.subgroup
      elseif fd.subgroup then
        subgroup_name = fd.subgroup
      elseif recipe and recipe.subgroup then
        if recipe.subgroup == "fluid-recipes" then
          subgroup_name = "vanilla"
        else
          subgroup_name = recipe.subgroup
        end
      else
        subgroup_name = "vanilla"
      end
      local subgroup = subgroups[subgroup_name]
      local subgroup_order = subgroup and subgroup.order or "z"

      local group = groups[subgroup and subgroup.group or "vanilla"]
      local group_order = group and group.order or "z"

      barrel.subgroup = "angels-fluid-control-" .. subgroup_name
      barrel.order = fd.order or (recipe and recipe.order) or "z"

      if not data.raw["item-subgroup"][barrel.subgroup] then
        data:extend({
          {
            type = "item-subgroup",
            name = barrel.subgroup,
            group = "angels-fluid-control",
            order = "z-" .. group_order .. "-" .. subgroup_order,
          },
        })
      end

      barrel_routes(barrel.name, function(route, filling)
        route.subgroup, route.order = barrel.subgroup, barrel.order .. (filling and "-a" or "-b")
      end)
    end
  end
end

-------------------------------------------------------------------------------
-- CREATE VOID RECIPES --------------------------------------------------------
-------------------------------------------------------------------------------
require("__angelsrefining__/prototypes/void-recipes")(angelsmods.functions, object_icons, void_icon)

-------------------------------------------------------------------------------
-- ORE HANDLING ---------------------------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.ore_exists(ore_name)
  return data.raw.item[ore_name] and true or false
end

function angelsmods.functions.is_special_vanilla()
  return (not mods["angelssmelting"]) and not mods["bobplates"] and true or false
end

function angelsmods.functions.get_trigger_names()
  local special_vanilla = angelsmods.functions.is_special_vanilla()
  return {
    -- TIER 1 ORES
    ["iron-ore"] = "iron",
    ["angels-iron-nugget"] = special_vanilla and "iron" or "unused", -- special vanilla only
    ["angels-iron-pebbles"] = special_vanilla and "iron" or "unused", -- special vanilla only
    ["angels-iron-slag"] = special_vanilla and "iron" or "unused", -- special vanilla only
    ["copper-ore"] = "copper",
    ["angels-copper-nugget"] = special_vanilla and "copper" or "unused", -- special vanilla only
    ["angels-copper-pebbles"] = special_vanilla and "copper" or "unused", -- special vanilla only
    ["angels-copper-slag"] = special_vanilla and "copper" or "unused", -- special vanilla only
    -- TIER 1.5 ORES
    ["angels-tin-ore"] = "tin",
    ["angels-lead-ore"] = "lead",
    ["angels-quartz"] = "silicon",
    ["angels-nickel-ore"] = "nickel",
    ["angels-manganese-ore"] = "manganese",
    -- TIER 2 ORES
    ["angels-zinc-ore"] = "zinc",
    ["angels-bauxite-ore"] = "aluminium",
    ["angels-cobalt-ore"] = "cobalt",
    ["angels-silver-ore"] = "silver",
    ["angels-fluorite-ore"] = "fluorite", -- byproduct
    -- TIER 2.5 ORES
    ["angels-gold-ore"] = "gold",
    -- TIER 3 ORES
    ["angels-rutile-ore"] = "titanium",
    ["uranium-ore"] = "uranium",
    -- TIER 4 ORES
    ["angels-tungsten-ore"] = "tungsten",
    ["angels-thorium-ore"] = "thorium",
    ["angels-chrome-ore"] = "chrome",
    ["angels-platinum-ore"] = "platinum",
    -- BOB ORES
    ["bob-bauxite-ore"] = "aluminium",
    ["bob-cobalt-ore"] = "cobalt",
    ["bob-gold-ore"] = "gold",
    ["bob-lead-ore"] = "lead",
    ["bob-nickel-ore"] = "nickel",
    ["bob-quartz"] = "silicon",
    ["bob-rutile-ore"] = "titanium",
    ["bob-silver-ore"] = "silver",
    ["bob-thorium-ore"] = "thorium",
    ["bob-tin-ore"] = "tin",
    ["tungsten-ore"] = "tungsten",
    ["bob-zinc-ore"] = "zinc",
  }
end

function angelsmods.functions.ore_enabled(ore_name)
  if angelsmods.trigger.ores[angelsmods.functions.get_trigger_names()[ore_name] or ore_name] then
    return true
  end
  if angelsmods.trigger.refinery_products[ore_name] then
    return true
  end
  return false
end

function angelsmods.functions.get_ore_name(ore_name)
  local ore_lookup_table = {
    ["angels-copper-nugget"] = "angels-copper-nugget",
    ["angels-copper-pebbles"] = "angels-copper-pebbles",
    ["angels-copper-slag"] = "angels-copper-slag",
    ["angels-iron-nugget"] = "angels-iron-nugget",
    ["angels-iron-pebbles"] = "angels-iron-pebbles",
    ["angels-iron-slag"] = "angels-iron-slag",
    ["angels-bauxite-ore"] = mods["bobores"] and "bob-bauxite-ore" or "angels-bauxite-ore",
    ["angels-chrome-ore"] = "angels-chrome-ore",
    ["angels-cobalt-ore"] = mods["bobores"] and "bob-cobalt-ore" or "angels-cobalt-ore",
    ["copper-ore"] = "copper-ore",
    ["angels-fluorite-ore"] = "angels-fluorite-ore",
    ["angels-gold-ore"] = mods["bobores"] and "bob-gold-ore" or "angels-gold-ore",
    ["iron-ore"] = "iron-ore",
    ["angels-lead-ore"] = mods["bobores"] and "bob-lead-ore" or "angels-lead-ore",
    ["angels-nickel-ore"] = mods["bobores"] and "bob-nickel-ore" or "angels-nickel-ore",
    ["angels-platinum-ore"] = "angels-platinum-ore",
    ["angels-quartz"] = mods["bobores"] and "bob-quartz" or "angels-quartz",
    ["angels-rutile-ore"] = mods["bobores"] and "bob-rutile-ore" or "angels-rutile-ore",
    ["angels-silver-ore"] = mods["bobores"] and "bob-silver-ore" or "angels-silver-ore",
    ["angels-thorium-ore"] = mods["bobores"] and "bob-thorium-ore" or "angels-thorium-ore",
    ["angels-tin-ore"] = mods["bobores"] and "bob-tin-ore" or "angels-tin-ore",
    ["angels-tungsten-ore"] = mods["bobores"] and "tungsten-ore" or "angels-tungsten-ore",
    ["uranium-ore"] = "uranium-ore",
    ["angels-zinc-ore"] = mods["bobores"] and "bob-zinc-ore" or "angels-zinc-ore",
  }
  return ore_lookup_table[ore_name] or ore_name
end

-------------------------------------------------------------------------------
-- MODIFY CRAFTING_CATEGORY ---------------------------------------------------
-------------------------------------------------------------------------------
local function change_machine_categories(kind, name, request, adding)
  local machine = data.raw[kind] and data.raw[kind][name]
  if not machine then return end
  local current = machine.crafting_categories
  if not current and not adding then return end
  local requested = type(request) == "table" and request or {request}
  local list, seen, remove = {}, {}, {}
  local unused = "angels-unused-machine"
  if not adding then for _, category in pairs(requested) do remove[category] = true end end
  local function include(category)
    if category ~= unused and not remove[category] and not seen[category] then
      list[#list + 1], seen[category] = category, true
    end
  end
  for _, category in ipairs(current or {}) do include(category) end
  if adding then
    for _, category in pairs(requested) do
      if data.raw["recipe-category"][category] then include(category) end
    end
  end
  if not list[1] then
    if not (current and current[1]) and not (adding and requested[1] == unused) then return end
    if not data.raw["recipe-category"][unused] then return end
    list[1] = unused
  end
  machine.crafting_categories = list
end
function angelsmods.functions.add_crafting_category(kind, name, category)
  change_machine_categories(kind, name, category, true)
end
function angelsmods.functions.remove_crafting_category(kind, name, category)
  change_machine_categories(kind, name, category, false)
end

local function box_equal(b1, b2)
  if not (b1 and b2) then
    return false
  end

  local function pos_equal(p1, p2)
    if not (p1 and p2) then
      return false
    end

    local p1x = p1.x or p1[1] or nil
    local p2x = p2.x or p2[1] or nil
    if not (p1x and p1x == p2x) then
      return false
    end

    local p1y = p1.y or p1[2] or nil
    local p2y = p2.y or p2[2] or nil

    return (p1y and p1y == p2y)
  end

  if not pos_equal(b1.left_top or b1[1], b2.left_top or b2[1]) then
    return false
  end
  return pos_equal(b1.right_bottom or b1[2], b2.right_bottom or b2[2])
end

-------------------------------------------------------------------------------
-- MODIFY FAST_REPLACE_CATEGORY -----------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.set_fast_replace_category(crafting_machine_type, crafting_machine_name, next_upgrade)
  --search for new category (if needed), skip if identical
  if not data.raw[crafting_machine_type] then
    return
  end
  local crafting_machine1 = crafting_machine_name and data.raw[crafting_machine_type][crafting_machine_name]
  if not crafting_machine1 then
    return
  end
  local crafting_machine2 = next_upgrade and data.raw[crafting_machine_type][next_upgrade]
  if not crafting_machine2 then
    return
  end
  --get current FRC
  local FRC1 = crafting_machine1.fast_replaceable_group
  local FRC2 = crafting_machine2.fast_replaceable_group
  if FRC1 == FRC2 then
    return
  end

  if FRC2 then --change it
    if box_equal(crafting_machine1.collision_box, crafting_machine2.collision_box) then
      crafting_machine1.fast_replaceable_group = FRC2
      angelsmods.functions.set_fast_replace_category(
        crafting_machine_type,
        crafting_machine1.next_upgrade,
        crafting_machine1.name
      )
    else
      --boxes don't match... nil out the properties
      crafting_machine1.fast_replaceable_group = nil
      --clobber next_upgrade too
      crafting_machine1.next_upgrade = nil
    end
  else -- FRC2==nil
    crafting_machine2.fast_replaceable_group = FRC1 --transition 2 to 1?
    angelsmods.functions.set_fast_replace_category(
      crafting_machine_type,
      crafting_machine2.next_upgrade,
      crafting_machine2.name
    )
  end
end

-------------------------------------------------------------------------------
-- MODIFY NEXT_UPGRADE --------------------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.set_next_upgrade(crafting_machine_type, crafting_machine_name, next_upgrade)
  if not data.raw[crafting_machine_type] then
    return
  end
  local crafting_machine = data.raw[crafting_machine_type][crafting_machine_name]

  if not crafting_machine then
    return
  end

  crafting_machine.next_upgrade = next_upgrade
  if next_upgrade then
    angelsmods.functions.remove_flag(
      crafting_machine.minable and crafting_machine.minable.result or crafting_machine_name,
      "not-upgradable"
    )
  end
  --check upgrade_category
  angelsmods.functions.set_fast_replace_category(crafting_machine_type, crafting_machine_name, next_upgrade)
end

-------------------------------------------------------------------------------
-- CHECK IF TECH USES SCIENCE PACK --------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.tech_uses_science_pack(tech_name, pack)
  if type(tech_name) == "string" then
    local technology = data.raw.technology[tech_name]
    if technology and technology.unit and technology.unit.ingredients then
      for i, ingredient in pairs(technology.unit.ingredients) do
        if ingredient[1] == pack then
          return true
        end
      end
    end
  end

  return false
end

-------------------------------------------------------------------------------
-- SET ELEVATED RAIL COLLISION FOR BUILDINGS --------------------------------------------
-------------------------------------------------------------------------------
function angelsmods.functions.set_building_collision_mask(b_type, layers_to_add)
  -- Function can also be used for adding other collision layers

  if b_type == "asm" then
    b_type = "assembling-machine"
  end

  local mask_util = require("__core__/lualib/collision-mask-util")

  -- Default layers for buildings that elevated rails can pass over freely
  local collision_mask = table.deepcopy(mask_util.get_default_mask(b_type))

  -- Add elevated rail collision layer (and any other layers if applicable)
  for _, layer in pairs(layers_to_add) do
    collision_mask.layers[layer] = true
  end

  return collision_mask
end

-------------------------------------------------------------------------------
-- PATCH RECYCLING RECIPES IF QUALITY IS ENABLED ------------------------------
-------------------------------------------------------------------------------
local recycling_updates = require("prototypes.recycling-updates")
angelsmods.functions.patch_recycling_recipes = recycling_updates.recipes
angelsmods.functions.patch_self_recycling_recipes = recycling_updates.items
