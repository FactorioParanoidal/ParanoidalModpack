local util = require("warheads")

-- Keep the original selection order: first matching trigger, last matching delivery
-- within it. A single delivery without a requested carrier field is used as-is.
local function find_delivery(trigger, field)
  local delivery = trigger.action_delivery
  if not delivery then return end
  if delivery.type then
    if not field or delivery[field] then return delivery end
    return
  end
  local match
  for _, part in ipairs(delivery) do
    if (field and part[field]) or (not field and part.type == "instant") then match = part end
  end
  return match
end

local function copy_action(source, field, name)
  local action = table.deepcopy(source)
  local delivery
  if action and action.type then
    delivery = find_delivery(action, field)
  elseif action then
    for _, trigger in ipairs(action) do
      delivery = find_delivery(trigger, field)
      if delivery then break end
    end
  end
  if not delivery then
    error("Warheads: no matching " .. (field or "target") .. " delivery for " .. tostring(name))
  end
  return action, delivery
end

-- A TriggerEffect can be one named effect or an array. Never add numeric keys to a named effect.
local function append_nested(delivery, field, action)
  if not action then return end
  local effect = {type = "nested-result", action = action}
  local previous = delivery[field]
  if not previous then
    delivery[field] = {effect}
  elseif previous.type then
    delivery[field] = {previous, effect}
  else
    previous[#previous + 1] = effect
  end
end

local function add_layers(appearance, field, layers, extra)
  if not (layers or extra) then return end
  local target = appearance[field]
  if not target then
    target = {}
    appearance[field] = target
  end
  if layers then
    for _, layer in pairs(layers) do target[#target + 1] = layer end
  end
  if extra then target[#target + 1] = extra end
end

local function inherit_layers(appearances, occupied, field, entries)
  if not entries then return end
  for key, value in pairs(entries) do
    -- Named variants belong to the first donor. Numeric layers extend the default.
    if not occupied[key] then
      local index = type(key) == "number" and "default" or key
      local appearance = appearances[index]
      if not appearance then
        appearance = {}
        appearances[index] = appearance
      end
      if type(value) == "table" and value.filename == nil and value.icon == nil then
        add_layers(appearance, field, value)
      else
        add_layers(appearance, field, nil, value)
      end
    end
  end
end

local function sanitseWeapontype(weapontype)
  local item = weapontype.item or {}

  local result = {}
  result.type = weapontype.type -- projectile, artillery, land-mine, bullet, capsule, other...

  result.name = weapontype.baseName
  result.order = weapontype.baseOrder or weapontype.item.order

  result.size = {}
  result.size.max = weapontype.size or weapontype.max_size
  result.size.min = weapontype.min_size
  if (type(result.size.max)=="string") then
    result.size.max = util.sizes[result.size.max]
  else
    result.size.max = result.size.max or util.sizes["all"]
  end
  if (type(result.size.min)=="string") then
    result.size.min = util.sizes[result.size.min]
  else
    result.size.min = result.size.min or util.sizes["none"]
  end
  if(weapontype.override) then
    result.override = weapontype.override
    return result
  end

  local appearance_fallbacks_tmp = table.deepcopy(weapontype.appearance_fallbacks) or {}

  if(weapontype.appearance_fallback) then
    table.insert(appearance_fallbacks_tmp, weapontype.appearance_fallback)
  end
  local appearance_fallbacks = {weapontype}
  for _,f in pairs(appearance_fallbacks_tmp) do
    if(weaponTypes[f]) then
      table.insert(appearance_fallbacks, weaponTypes[f])
    end
  end

  result.appearance = {}
  result.appearance.image_base_shift = weapontype.image_base_shift
  result.appearance.image_warhead_shift = weapontype.image_warhead_shift
  result.appearance.ignore_warhead_image = weapontype.ignore_warhead_image

  result.appearances = {}

  if weapontype.icon or weapontype.picture or weapontype.light then
    local default = {}
    if weapontype.icon then default.icons = {weapontype.icon} end
    if weapontype.picture then default.pictures = {weapontype.picture} end
    if weapontype.light then default.lights = {weapontype.light} end
    result.appearances.default = default
  end

  for _, fallback in pairs(appearance_fallbacks) do
    -- Snapshot keys once per donor so its icons, pictures and lights can coexist.
    -- No layer, tint or shift is read from the snapshot.
    local occupied = {}
    for key in pairs(result.appearances) do occupied[key] = true end
    inherit_layers(result.appearances, occupied, "icons", fallback.icons)
    inherit_layers(result.appearances, occupied, "pictures", fallback.pictures)
    inherit_layers(result.appearances, occupied, "lights", fallback.lights)
  end

  for _, appearance in pairs(result.appearances) do
    add_layers(appearance, "icons", weapontype.addon_icons, weapontype.addon_icon)
    add_layers(appearance, "pictures", weapontype.addon_pictures, weapontype.addon_picture)
    add_layers(appearance, "lights", weapontype.addon_lights, weapontype.addon_light)
  end

  if not result.appearances["default"] then
    result.appearances["default"] = {}
  end
  if (result.appearances["default"].icons == nil) then
    if(item.icon) then
      result.appearances["default"].icons = {{icon = item.icon, icon_size = item.icon_size}}
    else
      result.appearances["default"].icons = item.icons
    end
  end

  result.item = {}
  result.item.subgroup = weapontype.subgroup or item.subgroup
  result.item.stack_size = weapontype.stack_size or item.stack_size or 200
  -- inventory sounds of the base item (Paranoidal 9.0.0: the generated items had none)
  result.item.pick_sound = item.pick_sound
  result.item.drop_sound = item.drop_sound
  result.item.inventory_move_sound = item.inventory_move_sound

  result.item.magazine_size = weapontype.magazine_size or item.magazine_size or 1
  result.item.reload_time = weapontype.reload_time or item.reload_time or 0

  result.item.radius_color = weapontype.radius_color

  result.item.default_radius_color = weapontype.default_radius_color or item.radius_color

  result.item.target_type = weapontype.target_type
  if(item.ammo_type and not result.item.target_type) then result.item.target_type = item.ammo_type.target_type end
  result.item.target_type = result.item.target_type or "entity"

  result.item.range_modifier = weapontype.range_modifier
  if(item.ammo_type and not result.item.range_modifier) then result.item.range_modifier = item.ammo_type.range_modifier end
  result.item.range_modifier = result.item.range_modifier or 1

  result.item.cooldown_modifier = weapontype.cooldown_modifier
  if(item.ammo_type and not result.item.cooldown_modifier) then result.item.cooldown_modifier = item.ammo_type.cooldown_modifier end
  result.item.cooldown_modifier = result.item.cooldown_modifier or 1

  result.item.clamp_position = weapontype.clamp_position
  if(item.ammo_type and (result.item.clamp_position == nil)) then result.item.clamp_position = item.ammo_type.clamp_position end

  result.item.action_creator = weapontype.action_creator

  result.item.ammo_category = weapontype.ammo_category
  if(item.ammo_type and (result.item.ammo_category == nil)) then result.item.ammo_category = item.ammo_type.category end
  if(item.ammo_category and (result.item.ammo_category == nil)) then result.item.ammo_category = item.ammo_category end

  -- default action creators
  if not result.item.action_creator then
    local name = item.name or weapontype.base_item or weapontype.baseName
    if result.type == "projectile" or result.type == "artillery" or result.type == "stream" then
      local field = result.type == "stream" and "stream" or "projectile"
      result.item.action_creator = function (carrier, range_mult, target_action, final_action, source_action)
        local action, delivery = copy_action(item.ammo_type and item.ammo_type.action, field, name)
        delivery[field] = carrier
        if field == "projectile" and delivery.max_range then
          delivery.max_range = range_mult * delivery.max_range
        end
        append_nested(delivery, "source_effects", source_action)
        return action
      end
    elseif result.type == "land-mine" then
      result.item.action_creator = function (projectile, range_mult, target_action, final_action, source_action)
        if not (source_action or final_action or target_action) then return table.deepcopy(item.action) end
        local action, delivery = copy_action(item.action, nil, name)
        append_nested(delivery, "source_effects", source_action)
        append_nested(delivery, "target_effects", final_action)
        append_nested(delivery, "target_effects", target_action)
        return action
      end
    elseif result.type == "bullet" then
      result.item.action_creator = function (projectile, range_mult, target_action, final_action, source_action)
        local action, delivery = copy_action(item.ammo_type and item.ammo_type.action, nil, name)
        append_nested(delivery, "target_effects", target_action)
        append_nested(delivery, "target_effects", final_action)
        append_nested(delivery, "source_effects", source_action)
        return action
      end
    end
  end

  result.weapontype = weapontype

  result.recipe = {}
  result.recipe.result_count = weapontype.result_count or 1
  result.recipe.additional_results = weapontype.additional_results or {}

  result.recipe.ingredients = {{type = "item", name = weapontype.base_item, amount = 1}}
  if(weapontype.extra_ingredients) then
    for _,i in pairs(weapontype.extra_ingredients) do
      table.insert(result.recipe.ingredients, i)
    end
  end
  result.recipe.energy_required = weapontype.energy_required
  result.recipe.category = weapontype.recipe_category
  result.recipe.subgroup = weapontype.recipe_subgroup
  result.recipe.hide_from_player_crafting = weapontype.hide_from_player_crafting
  result.recipe.warhead_count = weapontype.warhead_count or result.item.magazine_size

  local mine = weapontype.landmine or data.raw["land-mine"]["land-mine"]
  result.land_mine = {}
  result.land_mine.corpse = weapontype.land_mine_corpse or mine.corpse
  result.land_mine.trigger_radius = weapontype.trigger_radius or mine.trigger_radius
  result.land_mine.max_health = weapontype.land_mine_max_health or mine.max_health
  result.land_mine.damaged_trigger_effect = weapontype.land_mine_damaged_trigger_effect or mine.damaged_trigger_effect
  result.land_mine.selection_box = weapontype.land_mine_selection_box or mine.selection_box
  result.land_mine.collision_box = weapontype.land_mine_collision_box or mine.collision_box
  result.land_mine.dying_explosion = weapontype.land_mine_dying_explosion or mine.dying_explosion

  local pictures = weapontype.land_mine_pictures
  if not (pictures and pictures.default) then
    -- A shared variant map must not acquire the first donor's default pictures.
    pictures = pictures and table.deepcopy(pictures) or {}
    pictures.default = {
      picture_safe = mine.picture_safe,
      picture_set = mine.picture_set,
      picture_set_enemy = mine.picture_set_enemy
    }
  end
  result.land_mine.pictures = pictures
  result.land_mine.minable = {
    mining_time = weapontype.land_mine_mining_time or mine.minable.mining_time,
    mining_particle = weapontype.land_mine_mining_particle or (mine.minable and mine.minable.mining_particle) or mine.mining_particle
  }

  --TODO: do this nicely
  if(weapontype.stream) then
    result.stream = weapontype.stream
    weapontype.projectile = weapontype.projectile or weapontype.stream
  end
  result.projectile = {}
  if weapontype.projectile then
    result.projectile.acceleration = weapontype.projectile_acceleration or weapontype.projectile.acceleration
    result.projectile.picture = weapontype.projectile_picture or weapontype.animation or weapontype.projectile.picture or weapontype.projectile.animation
    result.projectile.shadow = weapontype.projectile_shadow  or weapontype.projectile.shadow
    result.projectile.smoke = weapontype.projectile_smoke  or weapontype.projectile.smoke
    result.projectile.light = weapontype.projectile_light  or weapontype.projectile.light
    result.projectile.animation = weapontype.projectile_animation or weapontype.picture or weapontype.projectile.animation or weapontype.projectile.picture
    result.projectile.max_speed = weapontype.max_speed  or weapontype.projectile.max_speed
    result.projectile.collision_box = weapontype.collision_box or weapontype.projectile.collision_box
    result.projectile.force_condition = weapontype.force_condition or weapontype.projectile.force_condition

    result.projectile.height = weapontype.height or weapontype.height_from_ground or weapontype.projectile.height or weapontype.projectile.height_from_ground

    result.projectile.direction_only = weapontype.direction_only
    result.projectile.collide_anyway = weapontype.collide_anyway

    if(weapontype.direction_only == nil) then
      result.projectile.direction_only =  weapontype.projectile.direction_only
    end
    result.projectile.turn_speed = weapontype.turn_speed or weapontype.projectile.turn_speed

    result.projectile.reveal_map = weapontype.reveal_map
    if(result.projectile.reveal_map == nil) then
      result.projectile.reveal_map =  weapontype.projectile.reveal_map
    end
    if(result.projectile.reveal_map == nil) then
      result.projectile.reveal_map =  true
    end
    result.projectile.map_color = weapontype.map_color or weapontype.projectile.map_color
  else
    result.projectile.acceleration = weapontype.projectile_acceleration
    result.projectile.picture = weapontype.projectile_picture
    result.projectile.shadow = weapontype.projectile_shadow
    result.projectile.smoke = weapontype.projectile_smoke
    result.projectile.light = weapontype.projectile_light
    result.projectile.animation = weapontype.projectile_animation
    result.projectile.max_speed = weapontype.max_speed
    result.projectile.collision_box = weapontype.collision_box or {{0, 0}, {0, 0}}

    result.projectile.height = weapontype.height or weapontype.height_from_ground

    result.projectile.direction_only = weapontype.direction_only
    result.projectile.collide_anyway = weapontype.collide_anyway

    result.projectile.turn_speed = weapontype.turn_speed

    result.projectile.reveal_map = weapontype.reveal_map

    result.projectile.map_color = weapontype.map_color
  end

  return result
end






return sanitseWeapontype
