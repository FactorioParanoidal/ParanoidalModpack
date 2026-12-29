-- Local production only. Do not edit surface daylight, pollution or the
-- resource's mining properties: those are shared with ordinary machines.
local M = {}

function M.drill(r)
  local e = r.entity
  if e.fluids_count < 1 then return end -- a dry-only placement may have no live storage
  local name, blacklist
  if e.filter_slot_count > 0 then
    local filter = e.get_filter(1)
    name = type(filter) == "string" and filter or filter and filter.name
    if e.mining_drill_filter_mode == "blacklist" then blacklist, name = name, nil end
  end
  local ore = name and prototypes.entity[name]
  local target = e.mining_target
  if not ore and target and target.valid and target.name ~= blacklist then ore = target.prototype end
  if not ore then
    -- Some engine states do not expose a mining target until liquid is present.
    -- Prefer the native choice; otherwise look only within this drill's area.
    local filter = e.get_fluid_filter(1)
    local categories = e.prototype.resource_categories
    for _, deposit in pairs(e.surface.find_entities_filtered{area = e.mining_area, type = "resource"}) do
      local proto = deposit.prototype
      if deposit.name ~= blacklist and categories[proto.resource_category]
          and (not filter or filter.name == proto.mineable_properties.required_fluid)
          and (not ore or proto.name < ore.name) then ore = proto end
    end
  end
  local fluid = ore and ore.mineable_properties.required_fluid
  local inside = e.get_fluid(1)
  -- Only replace our own internal supply, never flush a player's connected segment.
  if inside and inside.name ~= fluid then
    if inside.name ~= r.reagent then return end
    e.clear_fluid(1)
    inside = nil
  end
  if not fluid or not prototypes.fluid[fluid] then r.reagent = nil; return end
  local space = e.get_fluid_capacity(1) - (inside and inside.amount or 0)
  if space > 0 and e.add_fluid(1, {name = fluid, amount = space}) > 0 then r.reagent = fluid end
end

local function light(surface)
  if surface.always_day then return 1 end
  local t = surface.daytime
  if t <= surface.dusk or t >= surface.dawn then return 1 end
  if t < surface.evening then return (surface.evening-t)/(surface.evening-surface.dusk) end
  if t > surface.morning then return (t-surface.morning)/(surface.dawn-surface.morning) end
  return 0
end

-- Snapshot shared by all obelisks in this sweep, never carried across ticks.
-- Compensate only the missing share. Pocket Dawn already produces at night.
function M.obelisk(r, covered)
  local e = r.entity
  local surface, network = e.surface, e.electric_network_id
  local day = light(surface)
  local extra, count = 0, 0
  if network and day < 0.75 and not e.disabled_by_script and not e.to_be_deconstructed() then
    local factor = surface.solar_power_multiplier * surface.get_property("solar-power")
      / prototypes.surface_property["solar-power"].default_value
    if factor > 0 then
      for _, panel in pairs(surface.find_entities_filtered{
        type = "solar-panel", position = e.position, radius = 25, force = e.force,
      }) do
        local id = panel.unit_number
        -- LuaEntity.active always reads false for non-updatable entities.
        if id and not covered[id] and panel.electric_network_id == network
            and (not panel.is_updatable or panel.active) and not panel.frozen and not panel.to_be_deconstructed() then
          local p = panel.prototype
          local property = p.solar_panel_solar_coefficient_property
          local noon = p.solar_panel_performance_at_day or 1
          local night = p.solar_panel_performance_at_night or 0
          local gap = 0.75 * noon - (noon * day + night * (1-day))
          if gap > 0 and (not property or property.name == "solar-power") then
            extra = extra + p.get_max_energy_production(panel.quality) * factor * gap
            count = count + 1
            covered[id] = true
          end
        end
      end
    end
  end
  -- Energy interfaces and get_max_energy_production both use joules per tick.
  if e.power_production ~= extra or not r.panels then
    e.electric_buffer_size = math.max(1, extra)
    e.power_production = extra
    if extra == 0 then e.energy = 0 end
  end
  r.panels, r.extra = count, extra
end

return M
