if minime.minime_character_scale == 1 then return end
minime.entered_file()
local scale = require("prototypes.scale")

-- Some mods use gun IDs without the vehicle's name. Prefer actual mounts,
-- retaining the original exclusions for vehicles created later in final fixes.
local mounted = {}
for _, family in ipairs({"car", "spider-vehicle"}) do
  for _, vehicle in pairs(data.raw[family] or minime.EMPTY_TAB) do
    for _, gun in pairs(vehicle.guns or minime.EMPTY_TAB) do mounted[gun] = true end
  end
end
for _, family in ipairs({"artillery-wagon", "artillery-turret"}) do
  for _, artillery in pairs(data.raw[family] or minime.EMPTY_TAB) do
    if artillery.gun then mounted[artillery.gun] = true end
  end
end
local excluded = {"car", "spidertron", "tank", "turret", "vehicle", "wagon"}
local function personal(name, gun)
  if gun.minime_ignore_me or mounted[name] or name:sub(1, 5) == "heli-" then return false end
  for _, word in ipairs(excluded) do
    if name:find(word, 1, true) then return false end
  end
  return true
end

local function projectile_parameters(parameters)
  if not parameters then return end
  local result = {}
  for i, pair in ipairs(parameters) do result[i] = {pair[1], scale.vector(pair[2])} end
  return result
end

local handlers = {}
function handlers.projectile(attack)
  attack.projectile_center = scale.vector(attack.projectile_center)
  attack.projectile_creation_distance = scale.length(attack.projectile_creation_distance)
  -- projectile_orientation_offset and the first tuple component are angles.
  attack.projectile_creation_parameters = projectile_parameters(attack.projectile_creation_parameters)
  if attack.projectile_creation_offsets then
    local offsets = {}
    for i, offset in ipairs(attack.projectile_creation_offsets) do offsets[i] = scale.vector(offset) end
    attack.projectile_creation_offsets = offsets
  end
  if attack.shell_particle then
    local shell = scale.copy(attack.shell_particle)
    shell.height = scale.length(shell.height)
    shell.height_deviation = scale.length(shell.height_deviation)
    shell.center = scale.vector(shell.center)
    shell.creation_distance = scale.length(shell.creation_distance)
    attack.shell_particle = shell
  end
end

function handlers.beam(attack)
  attack.source_offset = scale.vector(attack.source_offset)
end

function handlers.stream(attack)
  attack.gun_barrel_length = scale.length(attack.gun_barrel_length)
  attack.projectile_creation_parameters = projectile_parameters(attack.projectile_creation_parameters)
  local shift = attack.gun_center_shift
  if not shift then return end
  if shift.x or shift[1] then
    attack.gun_center_shift = scale.vector(shift)
  else
    local directions = scale.copy(shift)
    for _, key in ipairs({"north", "east", "south", "west"}) do directions[key] = scale.vector(shift[key]) end
    attack.gun_center_shift = directions
  end
end

local resized = {}
for name, gun in pairs(data.raw.gun) do
  local source = gun.attack_parameters
  local apply = source and handlers[source.type]
  if apply and personal(name, gun) then
    if not resized[source] then
      local attack = scale.copy(source)
      apply(attack)
      resized[source] = attack
    end
    gun.attack_parameters = resized[source]
  end
end
minime.entered_file("leave")
