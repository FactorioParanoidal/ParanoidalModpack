local raw = data.raw
local function option(name) return settings.startup["Use-Mod-Color-for-" .. name].value end
local function friendly(group, name, rgb, brightness)
  local entity = group and group[name]
  if entity then
    entity.friendly_map_color = {r = rgb[1] * brightness, g = rgb[2] * brightness, b = rgb[3] * brightness}
  end
end

-- Only paint known families. The belt is the colour reference, not the
-- entity prototype: a mod can supply a splitter without installing a belt.
local belts, splitters = raw["transport-belt"], raw.splitter
local lanes, tunnels = raw["lane-splitter"], raw["underground-belt"]
local loaders, compact_loaders = raw.loader, raw["loader-1x1"]
local function family(prefix, rgb, suffix)
  suffix = suffix or ""
  friendly(belts, prefix .. "transport-belt" .. suffix, rgb, 1)
  friendly(splitters, prefix .. "splitter" .. suffix, rgb, 0.8)
  friendly(lanes, prefix .. "lane-splitter" .. suffix, rgb, 0.8)
  friendly(tunnels, prefix .. "underground-belt" .. suffix, rgb, 0.7)
  local loader = prefix .. "loader" .. suffix
  friendly(loaders, loader, rgb, 0.9)
  friendly(compact_loaders, loader, rgb, 0.9)
end
local base, fast, express = {0.98, 0.73, 0}, {0.98, 0.27, 0.06}, {0.15, 0.67, 0.71}
local basic, ultimate, purple = {0.46, 0.47, 0.47}, {0.07, 1, 0.62}, {0.97, 0.07, 1}
family("", base)
family("fast-", fast)
family("express-", express)
-- Bob Logistics 2.1 reuses the unprefixed turbo IDs; standalone Space Age
-- and older installations with a separate Bob tier keep the green turbo.
local major, minor = (mods.boblibrary or ""):match("^(%d+)%.(%d+)")
local bob_turbo = mods.boblogistics and major and (tonumber(major) > 2 or tonumber(major) == 2 and tonumber(minor) >= 1)
family("turbo-", bob_turbo and purple or {0.549, 0.635, 0.063})
family("bob-turbo-", purple)
for _, prefix in ipairs({"", "bob-"}) do
  family(prefix .. "basic-", basic)
  family(prefix .. "ultimate-", ultimate)
end
family("kr-advanced-", {0.13, 0.92, 0.09})
family("kr-superior-", {0.82, 0.004, 0.97})
family("nuclear-", {0, 1, 0})
family("plutonium-", {0, 1, 0.91})

-- 5Dim: the first three tiers use the base belt and prefixed long tunnels.
local dim = {base, fast, express, {1, 0.63, 0.97}, {0.18, 0.75, 0.16}, {0.42, 0.28, 0.18},
  {0.45, 0.24, 0.61}, {0.87, 0.87, 0.87}, {0.98, 0.49, 0.06}, {0.44, 0.45, 1}}
local lengths = {30, 50}
for i, rgb in ipairs(dim) do
  local suffix = string.format("-%02d", i)
  if i >= 4 then family("5d-", rgb, suffix) end
  local prefix = i == 2 and "fast-" or i == 3 and "express-" or ""
  for _, length in ipairs(lengths) do
    friendly(tunnels, "5d-" .. prefix .. "underground-belt-" .. length .. suffix, rgb, 0.7)
  end
end

local function paint_all(kind, r, g, b)
  for _, entity in pairs(raw[kind] or {}) do entity.friendly_map_color = {r = r, g = g, b = b} end
end
if option("pipes") then
  paint_all("pipe", 0.35, 0.15, 0.62)
  paint_all("storage-tank", 0.22, 0.07, 0.45)
  paint_all("pump", 0.20, 0.05, 0.40)
  paint_all("pipe-to-ground", 0.28, 0.12, 0.496)
end
if option("heat-pipes") then paint_all("heat-pipe", 0.56, 0, 0) end
paint_all("reactor", 0.16, 0.73, 0.15)
paint_all("electric-pole", 0.65, 0.65, 0.65)
local steam = option("steam-generators")
for name, entity in pairs(raw.generator or {}) do
  if steam or not (name:find("steam-engine", 1, true) or name:find("steam-turbine", 1, true)) then
    entity.friendly_map_color = {r = 0, g = 0.35, b = 0.15}
  end
end
paint_all("radar", 0.49, 0.91, 0.75)
if option("roboports") then paint_all("roboport", 0.39, 0.53, 0.51) end

local function spawner(name, r, b)
  local entity = raw["unit-spawner"] and raw["unit-spawner"][name]
  if entity then entity.enemy_map_color = {r = r, g = 0.10, b = b} end
end
local function strafers(kind)
  for name, entity in pairs(raw[kind] or {}) do
    if name:find("strafer", 1, true) then entity.enemy_map_color = {r = 0.76, g = 0.22, b = 0.16} end
  end
end
spawner("biter-spawner", 1, 0.10)
spawner("spitter-spawner", 0.76, 0.16)
if mods["space-age"] then
  spawner("gleba-spawner", 0.76, 0.16)
  spawner("gleba-spawner-small", 0.76, 0.16)
  paint_all("fusion-reactor", 0.16, 0.73, 0.15)
  paint_all("fusion-generator", 0, 0.35, 0.15)
  strafers("spider-unit")
end
strafers("spider-leg")
for name, entity in pairs(raw.unit or {}) do
  if name:find("biter", 1, true) then entity.enemy_map_color = {r = 1, g = 0.33, b = 0.22}
  elseif name:find("spitter", 1, true) or name:find("pentapod", 1, true) then
    entity.enemy_map_color = {r = 0.76, g = 0.22, b = 0.16}
  end
end
for _, turret in pairs(raw.turret or {}) do turret.enemy_map_color = {r = 0.53, g = 0.10, b = 0.16} end
