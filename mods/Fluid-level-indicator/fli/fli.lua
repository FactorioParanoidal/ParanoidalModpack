if not fli then
    fli = {}
end

flientities = 
{
  "fluid-level-indicator",
  "fluid-level-indicator-straight",
}

require("fli/fli_gui")

-- Runtime settings are cached per load; control.lua calls fli_refresh_settings on change.
local update_interval, units_per_update
function fli_refresh_settings()
  update_interval = math.max(1, settings.global["update_every_x_tick"].value)
  units_per_update = settings.global["number_of_units_to_check_per_update"].value
end

local font_setting = settings.startup["font-picker"].value
local sprite_font = font_setting == "sprite"

-- Fluidbox volume per prototype name: constant for the session, read once instead of per update.
local capacity_by_name = {}

local function players_present()
  return #game.connected_players > 0
end

-- Update interval for on_nth_tick (control.lua registers the handler with it).
function fli_update_interval()
  if not update_interval then fli_refresh_settings() end
  return update_interval
end


local function get_digit(num, digit)

  local length = #num
  if digit < 1 or digit > length then
    return "flinumber "
  end
  return ("flinumber"..string.sub(num, length - digit + 1, length - digit + 1))
end


local function calc_color(fluid_count, fli_type)

  local r, g
  local b = 0
  local a = 1
  if fli_type == 1 then
    -- normal color
    r=0.8*math.max(0, fluid_count < 50 and 1 or (100 - fluid_count) / 50)
    g=0.8*math.max(0, tonumber((fluid_count >= 50 and fluid_count <= 100) and 1 or ((fluid_count >= 0 and fluid_count < 50) and fluid_count / 50 or 0)))
  elseif fli_type == 2 then
    g = 0.8 * math.max(0, ((fluid_count > 25 and fluid_count < 75) and 1 or (((fluid_count <= 25 and (fluid_count / 25)) or (fluid_count >= 75 and math.abs(50-fluid_count/50)) and (-(fluid_count-100) / 25) or 0))))
    r = 0.8* ((fluid_count < 25 or fluid_count > 75) and 1 or 2*math.abs(50 - fluid_count) / 50)
  elseif fli_type == 3 then
    r=0.8*math.max(0, tonumber((fluid_count >= 50 and fluid_count <= 100) and 1 or ((fluid_count >= 0 and fluid_count < 50) and fluid_count / 50 or 0)))
    g=0.8*math.max(0, fluid_count < 50 and 1 or (100 - fluid_count) / 50)
  else
    r = 0.2
    g = 0.65
    b = 1
  end
  local color = {r, g, b, a}
  return color
end


local function destroyit(globalcontainer)
  if globalcontainer ~= nil and globalcontainer.valid then
    globalcontainer.destroy()
  end
end


function removedfli(removed_entity)
  if not (removed_entity and removed_entity.valid) then return end
  for _, entityname in ipairs(flientities) do
    if removed_entity.name == entityname then
      local unit_number = removed_entity.unit_number
      storage.flis[unit_number] = nil
      storage.flitype[unit_number] = nil
      if storage.flishown then storage.flishown[unit_number] = nil end
      -- A cleared key must not stay the `next` cursor of the update loop.
      if storage.fliindex == unit_number then
        storage.fliindex = nil
      end
      if sprite_font then
        destroyit(storage.flidig1[unit_number])
        destroyit(storage.flidig10[unit_number])
        destroyit(storage.flidig100[unit_number])
        destroyit(storage.flidigpc[unit_number])

        storage.flidig1[unit_number] = nil
        storage.flidig10[unit_number] = nil
        storage.flidig100[unit_number] = nil
        storage.flidigpc[unit_number] = nil
      else
        destroyit(storage.flitexts[unit_number])
        storage.flitexts[unit_number] = nil
      end
    end
  end
end


-- Render objects are attached to the indicator entity (target with offset): they follow it
-- without per-update moves and the engine removes them together with the entity.
local function create_textbox(fli, surface)

  local unit_number = fli.unit_number
  if sprite_font then
    storage.flidig100[unit_number] = rendering.draw_sprite(
    {
      sprite = "flinumber ",
      target = {entity = fli, offset = {-0.29, -0.06}},
      surface = surface,
      tint = {r=1.0,  g=0.0,  b=0.0, a=0.9},
      x_scale = 0.05,
      y_scale = 0.05,
    })
    storage.flidig10[unit_number] = rendering.draw_sprite(
    {
      sprite = "flinumber ",
      target = {entity = fli, offset = {-0.12, -0.06}},
      surface = surface,
      tint = {r=1.0,  g=0.0,  b=0.0, a=0.9},
      x_scale = 0.05,
      y_scale = 0.05,
    })
    storage.flidig1[unit_number] = rendering.draw_sprite(
    {
      sprite = "flinumber0",
      target = {entity = fli, offset = {0.1, -0.06}},
      surface = surface,
      tint = {r=1.0,  g=0.0,  b=0.0, a=0.9},
      x_scale = 0.05,
      y_scale = 0.05,
    })
    storage.flidigpc[unit_number] = rendering.draw_sprite(
    {
      sprite = "flinumberpc",
      target = {entity = fli, offset = {0.28, -0.06}},
      surface = surface,
      tint = {r=1.0,  g=0.0,  b=0.0, a=0.9},
      x_scale = 0.05,
      y_scale = 0.05,
    })
  elseif font_setting == "default" then
    storage.flitexts[unit_number] = rendering.draw_text(
    {
      text = "0%",
      surface = surface,
      target = {entity = fli, offset = {0, -0.34}},
      color = {r=1,g=0,b=0,a=0.9},
      scale = 0.90,
      font = font_setting,
      alignment = "center",
      vertical_alignment = "top",
      time_to_live = 0
    })
  else
    storage.flitexts[unit_number] = rendering.draw_text(
    {
      text = "0%",
      surface = surface,
      target = {entity = fli, offset = {0.03, -0.32}},
      color = {r=1,g=0,b=0,a=0.9},
      scale = 1,
      font = font_setting,
      alignment = "center",
      vertical_alignment = "top",
      time_to_live = 0
    })
  end
end


local function fli_update()

  local flis = storage.flis
  if not next(flis) then return end
  local flitype = storage.flitype
  -- Last shown "<digits>:<type>" per indicator: render objects are written only when it changes.
  -- In storage, not a module local: render writes are game state and must match on every client.
  local shown = storage.flishown
  if not shown then
    shown = {}
    storage.flishown = shown
  end

  local cursor = storage.fliindex
  if cursor and not flis[cursor] then cursor = nil end
  for visit = 1, units_per_update do
    local index, fli = next(flis, cursor)
    if not index then
      cursor = nil
      -- Wrap at the start of an update, not in the same pass: a full slice
      -- at the end must not cost an empty update or read a small list twice.
      if visit == 1 then index, fli = next(flis) end
      if not index then break end
    end

    if fli.valid then
      cursor = index
      local fli_type = flitype[index]
      if not fli_type then
        fli_type = 1
        flitype[index] = 1
      end
      local fluid_count = 0
      -- The indicator is a storage tank with one fluidbox: the entity amount is that fluidbox amount.
      local amount = fli.get_fluid_count()

      if amount > 0 then
        local capacity = capacity_by_name[fli.name]
        if not capacity then
          capacity = fli.get_fluid_capacity(1) -- Factorio 2.1: LuaEntity::fluidbox was removed
          capacity_by_name[fli.name] = capacity
        end
        fluid_count = (amount / capacity) * 100
      end

      local digits = string.format("%.f", fluid_count)
      local key = digits .. ":" .. fli_type
      if sprite_font then
        local dig1 = storage.flidig1[index]
        if not (dig1 and dig1.valid) then
          create_textbox(fli, fli.surface)
          dig1 = storage.flidig1[index]
          shown[index] = nil
        end
        if shown[index] ~= key then
          shown[index] = key
          local color = calc_color(fluid_count, fli_type)
          local dig10, dig100, digpc = storage.flidig10[index], storage.flidig100[index], storage.flidigpc[index]
          dig1.sprite = get_digit(digits, 1)
          dig10.sprite = get_digit(digits, 2)
          dig100.sprite = get_digit(digits, 3)
          dig1.color = color
          dig10.color = color
          dig100.color = color
          digpc.color = color
        end
      else
        local text = storage.flitexts[index]
        if not (text and text.valid) then
          create_textbox(fli, fli.surface)
          text = storage.flitexts[index]
          shown[index] = nil
        end
        if shown[index] ~= key then
          shown[index] = key
          text.text = digits.."%"
          text.color = calc_color(fluid_count, fli_type)
        end
      end
    else
      -- Continue after the last surviving key: `next` must not use a deleted key.
      if sprite_font then
        destroyit(storage.flidig1[index])
        destroyit(storage.flidig10[index])
        destroyit(storage.flidig100[index])
        destroyit(storage.flidigpc[index])
        storage.flidig1[index] = nil
        storage.flidig10[index] = nil
        storage.flidig100[index] = nil
        storage.flidigpc[index] = nil
      else
        destroyit(storage.flitexts[index])
        storage.flitexts[index] = nil
      end
      flitype[index] = nil
      shown[index] = nil
      flis[index] = nil
    end
  end
  storage.fliindex = cursor
end


-- Registered with script.on_nth_tick(update interval) in control.lua.
function flion_tick(event)

  if not update_interval then fli_refresh_settings() end
  if not storage.fli_attached_targets then
    -- Older saves: render objects were placed by position and moved on every update.
    register_flis()
  end
  if players_present() then
    fli_update()
  end
end


function placedfli(placed_entity)
  if not (placed_entity and placed_entity.valid) then return end
  local id = placed_entity.unit_number
  if not id or storage.flis[id] == placed_entity then return end
  for _, entityname in ipairs(flientities) do
    if placed_entity.name == entityname then
      storage.flis[id] = placed_entity
      if storage.flishown then storage.flishown[id] = nil end
      create_textbox(placed_entity, placed_entity.surface)
      -- A new indicator joins the scan without skipping the existing indicators.
      storage.flitype[id] = 1
      return
    end
  end
end


function register_flis()
  rendering.clear("Fluid-level-indicator")
  -- New render objects show the initial "0": every indicator is written on its next update.
  storage.flishown = {}
  for _,surface in pairs(game.surfaces) do
    for _, name in pairs(flientities) do
      for _,found in pairs(surface.find_entities_filtered{name = name}) do
        if found.unit_number~=nil then
          storage.flis[found.unit_number] = found
          if storage.flitype[found.unit_number] == nil then
            storage.flitype[found.unit_number] = 1
          end
          create_textbox(found, surface)
          storage.fliindex = found.unit_number
        end
      end
    end
  end
  storage.fliindex = nil
  storage.fli_attached_targets = true
end
