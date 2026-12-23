if not mods["zzzparanoidal"] then require("__MilesBobsExpansion2__/gfx-c1") end

-- Use Bob's 2×2 skin after Reskins, not obsolete 1.1 sheets. Retint only the
-- animated masks, not shadows, lights, frozen patches or status indicators.
local machines = data.raw["assembling-machine"]
local donor = machines["bob-electronics-machine-3"]
local graphics = donor and donor.graphics_set
if not (graphics and graphics.animation) then return end

local function retint(sprite, tint)
  if not sprite then return end
  if sprite.layers then
    for _, layer in ipairs(sprite.layers) do retint(layer, tint) end
  elseif sprite.north then
    for _, direction in ipairs({"north", "east", "south", "west"}) do retint(sprite[direction], tint) end
  elseif sprite.tint and not (sprite.draw_as_shadow or sprite.draw_as_light or sprite.draw_as_glow) then
    local alpha = sprite.tint.a or sprite.tint[4]
    sprite.tint = {r = tint.r, g = tint.g, b = tint.b, a = alpha}
  end
end

for _, row in ipairs({
  {"electronics-machine-4", {r = 0.3, g = 0.9, b = 0.35}},
  {"electronics-machine-5", {r = 0.25, g = 0.75, b = 1}},
}) do
  local machine = machines[row[1]]
  if machine then
    local own = machine.graphics_set or {}
    own.animation = table.deepcopy(graphics.animation)
    retint(own.animation, row[2])
    machine.graphics_set = own
  end
end
