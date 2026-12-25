if not settings.startup['bobmods-power-nuclear'].value then return end
local tiers = require('prototypes.nuclear-series')
local base = data.raw.reactor[tiers[1].name]
local directory = '__bobpower__/graphics/nuclear-reactor/'
local function patch(suffix, y)
  return {sheet = {
    filename = directory .. 'reactor-connect-patches' .. suffix .. '.png',
    width = 64, height = 64, variation_count = 12, scale = 0.5, y = y,
  }}
end

local additions = {}
for tier, spec in ipairs(tiers) do
  local entity = tier == 1 and base or table.deepcopy(base)
  entity.name = spec.name
  entity.consumption = spec.power
  entity.fast_replaceable_group = 'nuclear-reactor'
  entity.next_upgrade = tiers[tier + 1] and tiers[tier + 1].name or nil
  if tier == 1 then
    entity.heat_buffer = table.deepcopy(entity.heat_buffer)
    entity.use_fuel_glow_color = true
    entity.default_fuel_glow_color = {0, 1, 0, 1}
    entity.working_light_picture = {
      filename = directory .. 'reactor-lights.png', width = 320, height = 320,
      scale = 0.5, shift = {-0.03125, -0.1875}, blend_mode = 'additive', draw_as_glow = true,
    }
  else
    -- These are replacements, not nested merges of the donor's minable
    -- results, icon layers, placement item or upgrade destination.
    entity.icon, entity.icons, entity.icon_size = '__base__/graphics/icons/nuclear-reactor.png', nil, 64
    entity.minable = {mining_time = 0.5, result = spec.name}
    if entity.placeable_by then entity.placeable_by = {item = spec.name, count = 1} end
    entity.max_health = spec.health
    entity.heat_buffer.max_temperature = spec.pipe.max
    additions[#additions + 1] = entity
  end
  entity.heat_buffer.max_transfer = spec.transfer
  entity.localised_description = {'', {'entity-description.nuclear-reactor'},
    {'entity-description.bob-reactor-max-temperature', tostring(entity.heat_buffer.max_temperature or spec.pipe.max)}}
  entity.lower_layer_picture = {
    filename = directory .. 'reactor-pipes' .. spec.suffix .. '.png',
    width = 320, height = 316, scale = 0.5, shift = {-0.03125, -0.15625},
  }
  entity.connection_patches_connected = patch(spec.suffix)
  entity.connection_patches_disconnected = patch(spec.suffix, 64)
end
data:extend(additions)
