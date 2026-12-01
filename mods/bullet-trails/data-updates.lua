local trails = {
  ["firearm-magazine"] = "bullet-beam-yellow-faint",
  ["piercing-rounds-magazine"] = "bullet-beam-red-faint",
  ["uranium-rounds-magazine"] = "bullet-beam-olive",
  ["bob-bullet-magazine"] = "bullet-beam-white-faint",
  ["bob-ap-bullet-magazine"] = "bullet-beam-white",
  ["bob-he-bullet-magazine"] = "bullet-beam-yellow",
  ["bob-flame-bullet-magazine"] = "bullet-beam-red",
  ["bob-acid-bullet-magazine"] = "bullet-beam-purple",
  ["bob-poison-bullet-magazine"] = "bullet-beam-green-faint",
  ["bob-electric-bullet-magazine"] = "bullet-beam-cyan",
}

local function add_trail(ammo_type, trail_name)
  local actions = ammo_type.action
  if not actions then return end
  -- A bullet needs one tracer on its first direct, instant hit, not one per side effect.
  for _, action in ipairs(actions.type and {actions} or actions) do
    local deliveries = action.action_delivery
    if action.type == "direct" and deliveries then
      for _, delivery in ipairs(deliveries.type and {deliveries} or deliveries) do
        if delivery.type == "instant" then
          local effects = delivery.target_effects or {}
          if effects.type then effects = {effects} end
          delivery.target_effects = effects
          for _, effect in ipairs(effects) do
            if effect.type == "create-explosion" and effect.entity_name
              and effect.entity_name:sub(1, 12) == "bullet-beam-" then
              effect.entity_name = trail_name
              return
            end
          end
          effects[#effects + 1] = {type = "create-explosion", entity_name = trail_name}
          return
        end
      end
    end
  end
end

for name, ammo in pairs(data.raw.ammo) do
  local trail = trails[name] or (ammo.ammo_category == "bullet" and "bullet-beam-white-faint")
  if trail and ammo.ammo_type then
    local forms = ammo.ammo_type
    for _, form in ipairs(forms[1] and forms or {forms}) do
      add_trail(form, trail)
    end
  end
end
