-- Resource sliders affect weights, not the set of grid members. In particular
-- the configured enemy entry participates in the roll count even in peaceful mode.
local M={}
function M.catalog(config,ignored,has)
  local list,index={},{}
  for name,cfg in pairs(config) do
    if type(cfg)=="table" and (cfg.type=="resource-ore" or cfg.type=="resource-liquid") and has(name)
      and not ignored[name] and (cfg.allotment or 0)>0 then list[#list+1]=name end
  end
  table.sort(list)
  for k,name in ipairs(list) do index[name]=k end
  return list,index
end
function M.density(region,n,enemy,chance)
  local count=n+(enemy and 1 or 0)
  local rolls=math.min(math.ceil(count/10)-1,3)
  local none,expected=1,0
  for roll=0,rolls do
    local c=math.max(0,math.min(1,chance-roll*0.1))
    none,expected=none*(1-c),expected+c
  end
  local site_chance=1-none
  return site_chance,expected>0 and region*math.sqrt(site_chance/expected) or region
end
return M
