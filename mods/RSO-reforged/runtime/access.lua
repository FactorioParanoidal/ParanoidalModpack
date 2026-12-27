-- Player-facing features only. Do not query optional integrations while noise is
-- being generated, or while restoring local handlers in on_load.
local M = {}
function M.allowed(surface)
  if not (surface and surface.valid and storage.surfaces and storage.surfaces[surface.index]) then return false end
  local f = remote.interfaces.factorissimo
  if f and f.is_factorissimo_surface and remote.call("factorissimo","is_factorissimo_surface",surface.index) ~= false then return false end
  if not surface.valid then return false end
  local s = remote.interfaces["blueprint-sandboxes"]
  if s and s.is_lab_surface and remote.call("blueprint-sandboxes","is_lab_surface",surface.index) ~= false then return false end
  return surface.valid and storage.surfaces[surface.index] ~= nil
end

function M.enabled(map, name)
  local control = map.autoplace_controls and map.autoplace_controls[name]
  return not control or (control.size ~= 0 and control.size ~= "none")
end

-- Only inputs, not a mod-list version or translations. Keep one stamp per
-- surface, never per site. Ordering is significant in resources and forms.
local function fingerprint(out, t)
  local keys = {}
  for k in pairs(t or {}) do keys[#keys+1]=k end
  table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
  for _, k in ipairs(keys) do
    local v = t[k]
    out[#out+1] = tostring(k) .. "="
    if type(v)=="table" then out[#out+1]="{"; fingerprint(out,v); out[#out+1]="}"
    else out[#out+1]=tostring(v)..";" end
  end
end
function M.model(info, map, config)
  if not info then return end
  local out={"fields-1;"}
  local startup = {}
  for name, value in pairs(settings.startup) do
    if name:sub(1,4)=="rso-" or name=="alien-biomes-reforged-geology" then startup[name]=value.value end
  end
  fingerprint(out, {inputs=startup, seed=map.seed, controls=map.autoplace_controls,
    properties=map.property_expression_names, starts=map.starting_points, size=map.starting_area,
    resources=info.resources, cores=info.cores, forms=info.forms, config=config, profile=info.profile})
  return table.concat(out)
end
return M
