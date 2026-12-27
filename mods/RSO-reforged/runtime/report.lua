-- Formatting is shared by the forecast and the journal. Nothing here queries the map.
local C = require("config")
local access = require("runtime.access")
local R = {}
function R.amount(amount)
  if amount >= 1e6 then return string.format("~%.1fM", amount / 1e6) end
  return string.format("~%dk", math.floor(amount / 1000 + 0.5))
end

function R.grade(site)
  if site.grade < C.grade_poor then return "poor", {0.75, 0.75, 0.75} end
  if site.grade < C.grade_rich then return "normal", {1, 0.85, 0.4} end
  return "rich", {1, 0.55, 0.2}
end

function R.description(site)
  local text = {"", R.amount(site.estimate), ", ", {"rso-message.grade-" .. R.grade(site)}}
  if site.form then text[#text+1] = ", "; text[#text+1] = {"rso-message.form-" .. site.form} end
  for _, flag in ipairs({"vein", "core", "guard"}) do
    if site[flag] then text[#text+1] = ", "; text[#text+1] = {"rso-message.flag-" .. flag} end
  end
  if site.feature then text[#text+1] = ", "; text[#text+1] = {"rso-log.feature-" .. site.feature} end
  return text
end

function R.label(name)
  local p = name and prototypes.entity[name]
  return p and {"", "[img=entity/" .. name .. "] ", p.localised_name} or {"rso-log.unknown"}
end

function R.supply(name, details)
  local p = name and prototypes.entity[name]
  if not p or p.type ~= "resource" then return {"rso-log.unknown"} end
  local mine = p.mineable_properties
  local fluid = mine.required_fluid and prototypes.fluid[mine.required_fluid]
  local text = fluid and {"", "[img=fluid/" .. fluid.name .. "] ", fluid.localised_name} or {"rso-log.no-fluid"}
  if not details then return text end
  local products = {""}
  for i, product in ipairs(mine.products or {}) do
    if i > 5 then products[#products+1] = "…"; break end
    local group = product.type == "fluid" and prototypes.fluid or prototypes.item
    local proto = group[product.name]
    if i > 1 then products[#products+1] = ", " end
    products[#products+1] = proto and proto.localised_name or product.name
  end
  return {"rso-log.mining", text, products, mine.mining_time or "—"}
end

function R.needs(row)
  local primary = R.supply(row.name)
  if row.partner then return {"rso-log.pair", primary, R.supply(row.partner)} end
  return {"rso-log.single", primary}
end

function R.boost(surface, name)
  local setting = settings.startup["newbie_resourse"]
  return surface.name == "nauvis" and script.active_mods.zzzparanoidal and setting and setting.value
    and (name == "coal" or name == "angels-natural-gas" or name == "crude-oil" or name:match("^angels%-ore[1-6]$"))
end

-- A partner sighting is evidence for that partner only. Keep the historical
-- sighting on the card, but do not offer a stale or empty watch as ready ore.
function R.observed(row,name)
  if not name or row.stale or not row.seen[name] then return false end
  local w=row.watch
  if w and w.name==name then return not w.stale and w.latest and w.latest.complete and w.latest.amount>0 end
  return row.source~="area"
end
function R.backup(row,name)
  if R.observed(row,name) then return "backup-seen" end
  return row.seen[name] and "backup-recheck" or "backup-predicted"
end
function R.possible_core(c,row,name)
  local core=c.info.cores and c.info.cores[name]
  if not core or not prototypes.entity[core] then return end
  if row.seen[core] then return core end
  c.map=c.map or c.surface.map_gen_settings
  if settings.startup["rso-infinite-ore-threshold"].value<1 and access.enabled(c.map,"rso-fields") and access.enabled(c.map,core) then return core end
end

function R.distance(a,b)
  return math.floor(math.sqrt((a.x-b.x)^2 + (a.y-b.y)^2) + 0.5)
end

function R.gps(surface, p)
  return string.format("[gps=%d,%d,%s]", math.floor(p.x), math.floor(p.y), surface.name)
end

function R.status(row)
  if row.stale then return {"rso-log."..(row.stale=="model" and "model" or row.stale=="command" and "command" or "stale")} end
  if row.source == "area" then return {"rso-log.area"} end
  if row.confirmed then return {"rso-log.confirmed", R.label(row.found)} end
  if row.anchor then return {"rso-log.edge"} end
  if next(row.seen) then return {"rso-log.center"} end
  return {row.source == "survey" and "rso-log.prediction" or "rso-log.legacy"}
end
return R
