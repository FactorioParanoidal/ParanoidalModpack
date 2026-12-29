-- PRS full-motion sheets: rows are clockwise from north. Each layer has ONE
-- crop for the whole animation. Offsets in source pixels from the contact point.
local root = "__paranoidal-my-droids__/graphics/"
local atlas = {
  -- views, frames, base, shadow, emission; each crop = {width,height,dx,dy}
  ["repair"] = {8, 8, {84,110,0,-17}, {116,90,20,-5}, {64,62,0,-15}},
  ["courier"] = {8, 8, {84,114,0,-19}, {122,92,23,-6}, {64,78,0,-23}},
  ["scout"] = {8, 8, {84,116,0,-20}, {124,86,24,-3}, {64,88,0,-28}},
  ["lab"] = {8, 8, {84,104,0,-14}, {112,86,18,-3}, {64,62,0,-15}},
  ["power"] = {8, 8, {84,108,0,-16}, {116,86,20,-3}, {64,56,0,-12}},
  ["repair-dock"] = {1, 1, {68,96,0,-16}, {108,74,20,-5}},
  ["courier-dock"] = {1, 1, {68,102,0,-19}, {108,78,20,-7}},
  ["scout-dock"] = {1, 1, {68,110,0,-23}, {112,78,22,-7}},
  ["lab-dock"] = {1, 1, {68,100,0,-18}, {110,72,21,-4}},
  ["power-dock"] = {1, 1, {68,98,0,-17}, {106,72,19,-4}},
  ["courier-receiver"] = {1, 1, {68,78,0,-7}, {88,68,10,-2}},
  ["lab-bench"] = {1, 1, {68,86,0,-11}, {96,68,14,-2}},
  ["power-terminal"] = {1, 1, {68,86,0,-11}, {102,66,17,-1}},
  ["sweeper"] = {32, 8, {76,90,0,-11}, {94,82,13,-5}, {56,56,0,-14}},
  ["brush"] = {4, 14, {76,88,0,-8}, {90,78,11,-3}, {44,48,0,-16}},
  ["sweeper-dock"] = {4, 1, {132,162,0,-15}, {168,142,18,-5}, {74,92,-7,-22}},
  ["sweeper-port"] = {4, 1, {132,134,0,-1}},
  ["nanny"] = {16, 8, {80,106,0,-25}, {118,84,31,-6}, {48,38,0,-11}},
  ["offline"] = {1, 1, {72,80,0,-14}, {98,70,15,-5}},
}
local M = {display=root.."nanny/"}
local Nan = require("nane.shared")
M.terminal = settings.startup[Nan.settings.look].value == "own"

function M.icon(name, tech)
  if name=="nanny" and not M.terminal then
    return Nan.mod .. (tech and "/graphics/technology/nan-e.png" or "/graphics/icons/nan-e.png")
  end
  if name=="sweeper" or name=="sweeper-dock" then
    local mo = require("mo.shared")
    if settings.startup[mo.settings.graphics].value=="overlay" then
      return mo.mod .. (tech and "/graphics/technology/" or "/graphics/icons/") .. (name=="sweeper" and mo.bot or mo.dock) .. ".png"
    end
  end
  return root .. name .. (tech and "/tech.png" or "/icon.png")
end

-- A dock has four static pictures and four floor sprites, not a RotatedAnimation.
-- The zero-based picture selects one row without shifting its physical origin.
function M.sprite(name, picture)
  local spec = atlas[name]
  local function layer(role, box)
    if not box then return nil end
    local p = {filename=root..name.."/"..role..".png", width=box[1], height=box[2],
      scale=0.5, shift={box[3]/64, box[4]/64}}
    if picture ~= nil then
      assert(spec[2]==1 and picture>=0 and picture<spec[1], name)
      p.y=picture*box[2]
    elseif spec[1]>1 then
      p.direction_count, p.frame_count, p.line_length = spec[1], spec[2], spec[2]
    end
    if role=="shadow" then p.draw_as_shadow=true end
    if role=="glow" then p.draw_as_glow=true; p.blend_mode="additive" end
    return p
  end
  return {layers={layer("base",spec[3]),layer("shadow",spec[4]),layer("glow",spec[5])}}
end

return M
