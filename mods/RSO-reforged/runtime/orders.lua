-- The radar owns payment and the one pending request. This module has no queue,
-- timers, free preview, or unbounded list of potential targets.
local ledger = require("runtime.ledger")
local report = require("runtime.report")
local access = require("runtime.access")
local M = {}
local function L(key,...) return {"rso-log."..key,...} end
local function directions() return settings.global["rso-targeting"].value ~= "nearest" end
function M.sector(dx,dy)
  -- 1=N, clockwise. Half-open sectors, including across the atan2 seam.
  return math.floor(math.atan2(dx,-dy)*4/math.pi+0.5)%8+1
end
function M.rank(order,origin,site)
  if order.kind=="direction" then return M.sector(site.x-origin.x,site.y-origin.y)==order.value and 0 or 1 end
  if site.name==order.value then return 0 end
  return site.partner==order.value and 1 or 2
end
function M.outcome(order,rank)
  if not order then return "nearest" end
  if rank==0 then return order.kind=="resource" and "primary" or "sector" end
  return order.kind=="resource" and rank==1 and "partner" or "alternative"
end
local function resource_enabled(surface, name, map)
  local config = storage.surfaces[surface.index].config[name]
  return config and access.enabled(map,config.autoplace_name or name) and prototypes.entity[name]
end
local function valid_order(order, surface, info)
  if not (directions() and type(order)=="table" and type(order.number)=="number") then return false end
  if order.kind=="direction" then
    local d=order.value
    return type(d)=="number" and d>=1 and d<=8 and d%1==0
  end
  if order.kind=="resource" and settings.global["rso-targeting"].value=="resource" then
    for _, name in ipairs(info.resources) do
      if name==order.value then return resource_enabled(surface,name,surface.map_gen_settings) end
    end
  end
  return false
end
function M.own(p, radar)
  return p and p.valid and p.connected and radar and radar.valid and radar.name=="ore-radar"
    and p.force==radar.force and p.surface==radar.surface
end
function M.panel(index,radar)
  local p=game.get_player(index)
  if not M.own(p,radar) then return end
  local info=M.info(p.surface)
  if not info or not M.own(p,radar) then return end
  local map=p.surface.map_gen_settings
  local result={choices={{kind="nearest",caption=L("nearest")}}}
  local b=ledger.get(p.surface.index,p.force.index)
  if b then
    for i=#b.ids,1,-1 do
      local row=b.rows[b.ids[i]]
      if row.origin and row.origin.unit==radar.unit_number then
        local mode=settings.get_player_settings(p)["rso-card-view"].value
        local icon=prototypes.entity[row.name] and "[img=entity/"..row.name.."]" or "?"
        result.last={"",icon," ",report.gps(p.surface,row)}
        if mode~="icon" then
          result.last={"",result.last,"\n",report.status(row)}
          if mode=="details" then result.last={"",result.last,"\n",report.needs(row)} end
        end
        break
      end
    end
  end
  if not access.enabled(map,"rso-fields") then result.disabled=L("disabled"); return result end
  if directions() then
    for i=1,8 do result.choices[#result.choices+1]={kind="direction",value=i,caption=L("dir-"..i)} end
  end
  if settings.global["rso-targeting"].value=="resource" then
    for _,name in ipairs(info.resources) do
      if resource_enabled(p.surface,name,map) then
        result.choices[#result.choices+1]={kind="resource",value=name,caption=report.label(name)}
      end
    end
  end
  return result
end
function M.execute(si,fi,radar,origin,order)
  if not (radar and radar.valid and radar.name=="ore-radar" and radar.surface.index==si
    and radar.force.index==fi and type(origin)=="table" and radar.unit_number==origin.unit) then
    return {status="unsupported"}
  end
  local info=M.info(radar.surface)
  if not (info and radar.valid and radar.surface.index==si and radar.force.index==fi) then return {status="unsupported"} end
  -- A withdrawn policy can't be bypassed with a queued request. This is still ONE attempt.
  local active=valid_order(order,radar.surface,info) and order or nil
  local position, outcome=M.forecast(si,fi,origin,true,active)
  return {status=position and "marked" or "empty",position=position,outcome=active and outcome or "nearest"}
end
function M.setup(info,forecast) M.info=info; M.forecast=forecast end
return M
