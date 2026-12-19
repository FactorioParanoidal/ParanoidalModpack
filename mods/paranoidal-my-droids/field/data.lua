local C = require("field.shared")
local path = "__" .. C.mod .. "__/field/"
local gfx = path .. "graphics/"
local icon = function(name) return gfx .. "icons/" .. name .. ".png" end
local function short(name) return name:sub(#C.prefix + 1) end
local group = C.prefix .. "equipment"
local collection = {{type = "item-subgroup", name = group, group = "logistics", order = "zz-bnl-field"}}
local function add(p) collection[#collection + 1] = p end
local function static_picture(name)
  return { layers = {
    {filename = gfx .. "stations/" .. name .. ".png", width = 128, height = 120, scale = 0.5, shift = {0, -0.28125}},
    {filename = gfx .. "stations/shared-shadow.png", width = 128, height = 120, scale = 0.5,
      shift = {0, -0.28125}, draw_as_shadow = true},
  }}
end
local function building(name, kind, hp)
  return {
    type = kind, name = name, icon = icon(short(name)), icon_size = 64,
    flags = {"placeable-neutral", "player-creation", "not-rotatable", "not-upgradable"},
    minable = {mining_time = 0.25, result = name}, max_health = hp,
    collision_box = {{-0.36, -0.36}, {0.36, 0.36}}, selection_box = {{-0.5, -0.55}, {0.5, 0.5}},
    picture = static_picture(short(name)),
  }
end
local function container(name, hp)
  local p = building(name, "container", hp)
  p.inventory_size, p.inventory_type, p.quality_affects_inventory_size = C.chest_size, "normal", false
  add(p)
end
for _, role in ipairs(C.roles) do
  local d = C.role[role]
  container(d.dock, 240)
  if d.port and role ~= "power" then container(d.port, 200) end
  local function sheet(shadow)
    return {filename = gfx .. "robots/" .. (shadow and "shared-shadow" or role) .. ".png",
      width = 104, height = 112, scale = 0.5, shift = {0, -0.3125},
      direction_count = 8, frame_count = shadow and 1 or 4, line_length = 4,
      repeat_count = shadow and 4 or nil, draw_as_shadow = shadow or nil}
  end
  add({type = "unit", name = d.body, icon = icon(role), icon_size = 64, hidden = true,
    flags = {"placeable-player", "player-creation", "placeable-off-grid", "not-blueprintable", "not-deconstructable"},
    max_health = d.hp, collision_box = {{-0.23, -0.23}, {0.23, 0.23}},
    selection_box = {{-0.48, -0.80}, {0.48, 0.34}},
    collision_mask = {layers = {player = true, train = true, is_object = true, water_tile = true}, not_colliding_with_itself = true},
    movement_speed = d.speed, distance_per_frame = 0.16, rotation_speed = 0.035,
    vision_distance = 0, radar_range = 0, distraction_cooldown = 300,
    can_open_gates = true, has_belt_immunity = true, affected_by_tiles = false,
    ai_settings = {do_separation=false, destroy_when_commands_fail=false, allow_try_return_to_spawner=false, join_attacks=false},
    run_animation = {layers = {sheet(false), sheet(true)}}, map_color = d.color,
    attack_parameters = {type = "projectile", ammo_category = C.prefix .. "no-action", range = 0, cooldown = 60,
      ammo_type = {target_type = "entity"}, animation = {layers = {sheet(false), sheet(true)}}},
  })
end
add({type = "ammo-category", name = C.prefix .. "no-action", hidden = true})
local terminal = building(C.terminal, "electric-energy-interface", 260)
terminal.gui_mode, terminal.allow_copy_paste = "none", false
terminal.energy_production, terminal.energy_usage = "0W", "0W"
terminal.energy_source = {type = "electric", usage_priority = "dynamic", buffer_capacity = C.terminal_cap .. "J",
  input_flow_limit = "0W", output_flow_limit = "60kW", render_no_power_icon = false, render_no_network_icon = false}
add(terminal)
local function input(name, rate)
  -- Runtime debits joules per tick. Both input buffers hold two seconds at full rate.
  local watts = rate * 60
  add({type = "electric-energy-interface", name = name, icon = icon("chassis"), icon_size = 64,
    hidden = true, hidden_in_factoriopedia = true, selectable_in_game = false,
    flags = {"not-on-map", "not-blueprintable", "not-deconstructable", "not-selectable-in-game", "not-in-kill-statistics"},
    collision_mask = {layers = {}}, gui_mode = "none", energy_production = "0W", energy_usage = "0W",
    energy_source = {type = "electric", usage_priority = "secondary-input", buffer_capacity = (2 * watts) .. "J",
      input_flow_limit = watts .. "W", output_flow_limit = "0W", render_no_power_icon = false, render_no_network_icon = false}})
end
input(C.charge, C.charge_rate)
input(C.charge_power, C.power_rate)

local function item(suffix, order, count, place, crafting, time)
  local name = C.prefix .. suffix
  local p = {type = "item", name = name, icon = icon(suffix), icon_size = 64,
    stack_size = count, subgroup = group, order = order, place_result = place and name or nil}
  add(p)
  if not crafting then return end
  local ingredients = {}
  for _, pair in ipairs(crafting) do ingredients[#ingredients + 1] = {type = "item", name = pair[1], amount = pair[2]} end
  add({type = "recipe", name = name, categories = {"crafting"}, enabled = false, energy_required = time,
    ingredients = ingredients, results = {{type = "item", name = name, amount = 1}}, allow_productivity = false})
end
local circuit, cable, chest, iron, steel = "bob-basic-circuit-board", "copper-cable", "iron-chest", "iron-plate", "steel-plate"
item("chassis", "a", 20, false, {{iron,8},{"iron-gear-wheel",6},{circuit,4},{"electric-motor",2}}, 5)
item("repair-dock", "b", 10, true, {{chest,1},{iron,6},{cable,4},{circuit,2}}, 4)
item("courier-dock", "c-a", 10, true, {{chest,1},{steel,4},{cable,4},{circuit,4}}, 5)
item("courier-receiver", "c-b", 10, true, {{chest,1},{steel,2},{circuit,2}}, 3)
item("scout-dock", "d-a", 10, true, {{chest,1},{"radar",1},{circuit,4},{cable,4}}, 5)
item("sampling-kit", "d-b", 100, false, {{"wood",2},{cable,1}}, 2)
item("flora-specimen", "d-c", 100, false)
item("lab-dock", "e-a", 10, true, {{chest,1},{iron,8},{circuit,4},{cable,4}}, 5)
item("lab-bench", "e-b", 10, true, {{chest,1},{steel,4},{circuit,6}}, 6)
item("power-dock", "f-a", 10, true, {{chest,1},{"accumulator",1},{steel,4},{cable,8}}, 8)
item("power-terminal", "f-b", 10, true, {{"accumulator",1},{steel,2},{cable,4}}, 6)
local function technology(suffix, role, count, time, prerequisites, recipes)
  local effects = {}
  for _, n in ipairs(recipes) do effects[#effects + 1] = {type = "unlock-recipe", recipe = C.prefix .. n} end
  add({type = "technology", name = C.prefix .. suffix, icon = gfx .. "technology/" .. role .. ".png", icon_size = 128,
    order = "zz-bnl-field-" .. suffix, prerequisites = prerequisites, effects = effects,
    unit = {count = count, time = time, ingredients = {{"automation-science-pack",1},{"logistic-science-pack",1}}}})
end
local root = C.role.repair.tech
technology("service", "repair", 60, 15, {"automation", "logistic-science-pack"}, {"chassis", "repair-dock"})
technology("courier", "courier", 60, 20, {root, "steel-processing"}, {"courier-dock", "courier-receiver"})
technology("survey", "scout", 60, 20, {root, "radar"}, {"scout-dock", "sampling-kit"})
technology("assay", "lab", 80, 20, {root, "steel-processing", "angels-bio-wood-processing"}, {"lab-dock", "lab-bench"})
technology("power", "power", 100, 30, {root, "steel-processing", "electric-energy-accumulators"}, {"power-dock", "power-terminal"})
for _, role in ipairs(C.roles) do
  add({type = "sound", name = C.sound .. role, filename = path .. "sound/" .. role .. ".wav", volume = 0.24})
end
data:extend(collection)
