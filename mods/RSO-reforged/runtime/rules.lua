-- Read-only explanation of current inputs. A present-day rule is not evidence
-- that a particular patch was spawned under it. Never infer a preset from sliders.
local access=require("runtime.access")
local report=require("runtime.report")
local M={}
local function L(k,...) return {"rso-log."..k,...} end
local function num(n) return type(n)=="number" and string.format("%.4g",n) or "—" end
local function toggle(b) return L(b and "rule-on" or "rule-off") end
local function start(name) return settings.startup["rso-"..name].value end
local function sliders(map,key)
  local control=prototypes.autoplace_control[key]
  if not control then return L("rule-neutral") end
  local v=map.autoplace_controls and map.autoplace_controls[key]
  if not v then return L("rule-absent") end
  if not access.enabled(map,key) then return L("rule-off") end
  return L("rule-values",num(v.frequency),num(v.size),num(v.richness))
end
function M.draw(c,parent,row,width)
  local function line(text) c.ui.label(parent,text,width) end
  local map=c.map or c.surface.map_gen_settings
  line(L("rule-start",start("region-size")*32,num(start("global-size-mult")),num(start("global-richness-mult")),
    toggle(start("multi-resource-active")),toggle(start("guaranteed-ring"))))
  line(L("rule-fields",sliders(map,"rso-fields")))
  local config=storage.surfaces[c.surface.index].config
  local function resource(name)
    local cfg=config and config[name]
    if cfg and c.info.managed[name] then line(L("rule-resource",report.label(name),sliders(map,cfg.autoplace_name or name))) end
    if report.boost(c.surface,name) then line(L("rule-boost",report.label(name))) end
  end
  resource(row.name)
  if row.partner then resource(row.partner) end
  line(L("rule-weight",num(start("province-weight")),toggle(start("distance-composition"))))
  local chance=settings.global["rso-depletion-vein-chance"].value
  local mode=chance<=0 and "off" or settings.global["rso-depletion-mode"].value
  line(L("rule-runtime",L("rule-"..mode),settings.global["rso-observations"].value,settings.global["rso-measure-period"].value))
  line(L("rule-caution"))
end
return M
