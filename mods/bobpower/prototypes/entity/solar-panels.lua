if not settings.startup['bobmods-power-solar'].value then return end
-- Layer layout copied from reskins-library with permission.
local panels = require('prototypes.solar-series')
local base = data.raw['solar-panel']['solar-panel']
-- Body, mask and shadows share a canvas on the two Bob sizes only.
local layout = {
  {id = 'solar-panel-small', body = {180, 150, 5, 0.5}, radius = 1, power = {'26.67kW', '40kW', '60kW'}},
  {id = 'solar-panel', body = {230, 224, -3, 3.5}, radius = 1.5, shadow = {220, 180, 9.5, 6},
    overlay = {214, 180, 10.5, 6}, power = {[2] = '90kW', [3] = '135kW'}},
  {id = 'solar-panel-large', body = {308, 274, 5, 3.5}, radius = 2, power = {'106.67kW', '160kW', '240kW'}},
}
local function layer(path, rect)
  return {filename = path .. '.png', priority = 'high', width = rect[1], height = rect[2],
    shift = util.by_pixel(rect[3], rect[4]), scale = 0.5}
end
local function graphics(entity, spec, tier)
  local folder = '__bobpower__/graphics/' .. spec.id .. '/'
  local path = folder .. spec.id
  local shadow_path = (spec.shadow and '__base__/graphics/entity/solar-panel/' or folder .. 'base/') .. spec.id
  local mask = layer(path .. '-mask', spec.body)
  mask.blend_mode, mask.tint = 'additive', table.deepcopy(bobmods.lib.standard_tier_colors[tier + 1])
  local shadow = layer(shadow_path .. '-shadow', spec.shadow or spec.body)
  shadow.draw_as_shadow = true
  entity.picture = {layers = {layer(path .. '-baked', spec.body), mask, shadow}}
  entity.overlay = {layers = {layer(shadow_path .. '-shadow-overlay', spec.overlay or spec.body)}}
end
local function box(r) return {{-r, -r}, {r, r}} end
local additions = {}
for tier = 1, 3 do
  for size, spec in ipairs(layout) do
    local name = panels.name(tier, size)
    local entity = base
    if name ~= base.name then
      entity = {
        type = 'solar-panel', name = name, icon = '__base__/graphics/icons/solar-panel.png', icon_size = 64,
        localised_description = {'entity-description.solar-panel'},
        flags = size == 1 and tier > 1 and {'placeable-neutral', 'placeable-player', 'player-creation'}
          or {'placeable-neutral', 'player-creation'},
        minable = {mining_time = 0.5, result = name}, max_health = 50 * size * (tier + 1),
        corpse = size == 1 and 'medium-remnants' or 'big-remnants',
        collision_box = size == 2 and table.deepcopy(base.collision_box) or box(spec.radius - 0.1),
        selection_box = box(spec.radius), energy_source = {type = 'electric', usage_priority = 'solar'},
        production = spec.power[tier], impact_category = 'glass',
      }
      additions[#additions + 1] = entity
    end
    entity.fast_replaceable_group = 'solar-panel'
    entity.next_upgrade = tier < 3 and panels.name(tier + 1, size) or nil
    graphics(entity, spec, tier)
  end
end
data:extend(additions)
