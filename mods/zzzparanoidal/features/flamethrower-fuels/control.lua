local M = {}

local registry_name = "paranoidal-flamethrower-fuels"

local function supported(registry, name)
  if registry[name] then return registry[name] end
  -- Ranks created by HeroTurretRedux after this mod inherit the base turret's fuel list.
  local base = name:match("^hero%-turret%-%d+%-for%-(.+)$")
  return base and registry[base]
end

-- Called only from init/configuration_changed. The engine handles every shot and fire tick.
function M.sync()
  storage.paranoidal_flamethrower_fuels = nil
  local amount, count = 0, 0
  local descriptor = prototypes.mod_data[registry_name]
  local registry = descriptor and descriptor.data.allowed_by_turret
  if not registry then return {removed_amount = 0, turrets = 0} end
  for _, surface in pairs(game.surfaces) do
    for _, turret in pairs(surface.find_entities_filtered{type = "fluid-turret"}) do
      local allowed = supported(registry, turret.name)
      if allowed then
        -- The native and wagon variants use storage 1 for the external
        -- input and 2 for ammunition. A nil box prototype alone does not
        -- identify ammunition in 2.1. Leave unknown layouts untouched.
        if turret.fluids_count == 2 and not turret.get_fluid_box_prototype(2) then
          local fluid = turret.get_fluid(2)
          if fluid and not allowed[fluid.name] then
            local cleared = turret.clear_fluid(2)
            if cleared then
              amount = amount + cleared.amount
              count = count + 1
            end
          end
        end
      end
    end
  end
  if count > 0 then game.print({"paranoidal-flame.removed-gas", string.format("%.1f", amount), count}) end
  return {removed_amount = amount, turrets = count}
end

return M
