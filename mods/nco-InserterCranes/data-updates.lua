local make_entity = require("data.entity")
local make_item = require("data.item")
local make_recipe = require("data.recipe")
local cranes = require("cranes")

-- Check the actual providers, not their preferred settings. Never leave just
-- half a colour pair behind when a source item or recipe is missing.
local missing, active = {}, {}
local required = {"inserter", "item", "recipe"}
for _, pair in ipairs(cranes) do
  if not pair[4] or mods[pair[4]] then
    active[#active + 1] = pair
    for _, kind in ipairs(required) do
      if not data.raw[kind][pair[1]] then missing[#missing + 1] = kind .. "/" .. pair[1] end
    end
  end
end
if #missing > 0 then
  local hint = mods.boblogistics and " Use the Bob inserter overhaul (bobmods-logistics-inserteroverhaul) or a compatible provider." or ""
  error("nco-InserterCranes: missing crane bases: " .. table.concat(missing, ", ") .. "." .. hint, 0)
end

-- Build the unlock index only for a complete catalogue, before adding any crane.
local setup_technology = require("data.tech")
local function register(pair, wide)
  local source, name = pair[1], pair[wide and 2 or 3]
  local forced_ips
  if not pair[4] and not mods.bobinserters then forced_ips = wide and 324 or 108 end
  make_entity(source, name, wide, forced_ips)
  make_item(source, name, wide)
  make_recipe(source, name, wide)
  setup_technology(source, name)
end

for _, pair in ipairs(active) do
  register(pair, true)
  register(pair, false)
end
