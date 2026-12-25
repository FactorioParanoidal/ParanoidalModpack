-- AmmoType has no type discriminator. Triggers, deliveries and effects do.
-- Follow actual hits only; do not treat a muzzle flash as an impact.
local impact = {}
local function list(value)
  if not value then return {} end
  return value.type and {value} or value
end

function impact.forms(ammo, change)
  if not (ammo and ammo.ammo_type) then return end
  local forms = table.deepcopy(ammo.ammo_type)
  for _, form in ipairs(forms[1] and forms or {forms}) do change(form) end
  ammo.ammo_type = forms
end

local function visit(actions, hit, area, inside)
  for _, action in ipairs(list(actions)) do
    local splash = inside or action.type == "area"
    if area and action.type == "area" then area(action) end
    if action.type == "direct" or action.type == "area" then
      for _, delivery in ipairs(list(action.action_delivery)) do
        if delivery.type == "instant" and delivery.target_effects then
          local effects = list(delivery.target_effects)
          hit(delivery, effects, splash)
          for _, effect in ipairs(effects) do
            if effect.type == "nested-result" then visit(effect.action, hit, area, splash) end
          end
        end
      end
    end
  end
end

-- A second direct action may be purely visual. Grant the pierce component
-- once per source variant, alongside its physical hit, never on a splash.
function impact.pierce(form)
  local target, found
  visit(form.action, function(delivery, effects, splash)
    if splash then return end
    for _, effect in ipairs(effects) do
      if effect.type == "damage" and effect.damage then
        local kind = effect.damage.type
        if kind == "bob-pierce" then found = true end
        if kind == "physical" then target = target or delivery end
      end
    end
  end)
  if target and not found then
    local effects = list(target.target_effects)
    effects[#effects + 1] = {type = "damage", damage = {amount = 2, type = "bob-pierce"}}
    target.target_effects = effects
  end
end

function impact.damage(actions, direct, area, sticker)
  visit(actions, function(delivery, effects, splash)
    local amounts = direct
    if splash then amounts = area end
    if not amounts then return end
    local matched, present
    for _, effect in ipairs(effects) do
      if effect.type == "damage" and effect.damage then
        local amount = amounts[effect.damage.type]
        if amount then effect.damage.amount, matched = amount, true end
      elseif effect.type == "create-sticker" and effect.sticker == sticker then
        present = true
      end
    end
    if matched and sticker and not splash and not present and data.raw.sticker[sticker] then
      effects[#effects + 1] = {type = "create-sticker", sticker = sticker, show_in_tooltip = true}
      delivery.target_effects = effects
    end
  end)
end

function impact.protect_allies(projectile)
  if not projectile then return end
  projectile.force_condition = "not-same"
  if not projectile.action then return end
  local actions = table.deepcopy(projectile.action)
  visit(actions, function() end, function(area) area.force = "not-same" end)
  projectile.action = actions
end

-- This is the material branch, not the similarly named science-pack family.
function impact.alien_materials()
  local items, fluids = data.raw.item, data.raw.fluid
  return items["bob-alien-orange-alloy"] and items["bob-alien-blue-alloy"]
    and fluids["bob-alien-explosive"] and fluids["bob-alien-acid"]
    and fluids["bob-alien-fire"] and fluids["bob-alien-poison"] ~= nil
end

return impact
