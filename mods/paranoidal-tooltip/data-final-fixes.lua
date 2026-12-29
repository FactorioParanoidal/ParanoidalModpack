local mode = settings.startup["entity-origin-tooltip-mode"].value
if mode == "off" then return end

local targets = require("targets")
local catalogue = require("catalogue")
local render = require("lines")
local aliases = mode ~= "id" and require("names") or {}
local show_base = settings.startup["paranoidal-tooltip-show-base"].value
local owners, labels = {}, {}
local official = {base = true, quality = true, recycler = true, ["elevated-rails"] = true, ["space-age"] = true}

local function label(id, version)
  local own = id:lower():match("^paranoidal%-") or id:match("^zzzparanoidal") or id == "ParanoidalLocale"
  local colour = official[id] and "#b4bac2" or (own and "#f2c466" or "#6ec3f5")
  local text = aliases[id] or id
  if mode == "version" then text = text .. " " .. version end
  return "[color=" .. colour .. "]" .. text .. "[/color]"
end

-- Only expand active groups. No hooks, stack walking or per-entity runtime data.
for kind in pairs(targets) do
  local bucket, groups = data.raw[kind], catalogue[kind]
  if bucket and groups then
    local entries = {}
    owners[kind] = entries
    for id, block in pairs(groups) do
      local version = mods[id]
      if id == "core" or version then
        if id ~= "core" and (id ~= "base" or show_base) and not labels[id] then
          labels[id] = label(id, version)
        end
        for name in block:gmatch("[^\n]+") do
          if bucket[name] then entries[name] = id end
        end
      end
    end
  elseif bucket then
    -- Keep uncatalogued types in the missing-source diagnostics.
    owners[kind] = {}
  end
end
render(data.raw, targets, owners, labels)
