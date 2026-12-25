-- Only successful creates enter this registry. Older preview.surface/entities could be
-- recovered by name/position; neither is evidence of ownership.
local rooms = {}

function rooms.current(character)
  local r = storage.minime_preview_rooms and storage.minime_preview_rooms[character]
  if r and r.surface and r.surface.valid then return r end
end

function rooms.lookup(surface)
  for character, r in pairs(storage.minime_preview_rooms or minime.EMPTY_TAB) do
    if r.surface == surface then return character, r end
  end
end

function rooms.acquire(character, prefix, create, flags)
  local r = rooms.current(character)
  if r then return r, false end
  local base = prefix .. character
  local name, suffix = base, 0
  while game.get_surface(name) do
    suffix = suffix + 1
    name = base .. "-" .. suffix
  end
  local surface, created = create(name, flags)
  assert(created and surface and surface.valid, "minime: preview room was not created")
  surface.generate_with_lab_tiles = false
  surface.always_day = true
  surface.show_clouds = false
  r = {surface = surface, entities = {}}
  storage.minime_preview_rooms = storage.minime_preview_rooms or {}
  storage.minime_preview_rooms[character] = r
  return r, true
end

local function is_preview(e, character, surface)
  return e and e.valid and e.type == "character" and e.name == character and e.surface == surface
      and not e.player and not e.associated_player
end

-- Read-only lookup. A cached character table is not proof of slot ownership.
function rooms.get(character, slot)
  local r = rooms.current(character)
  local e = r and r.entities[slot]
  if e and is_preview(e, character, r.surface) then return e end
end

function rooms.entity(character, player, pos)
  local r = rooms.current(character)
  if not r then return end
  local e = r.entities[player.index]
  if not is_preview(e, character, r.surface) then
    e = r.surface.create_entity{name = character, position = pos, force = player.force, direction = defines.direction.south}
    if not is_preview(e, character, r.surface) then e = nil end
    r.entities[player.index] = e
  end
  if e then
    if not e.disabled_by_script then e.disabled_by_script = true end
    if e.force ~= player.force then e.force = player.force end
    if not minime.compare_colors(e.color, player.color) then e.color = player.color end
  end
  return e
end

function rooms.remove_one(character, slot)
  local r = rooms.current(character)
  if not r then return end
  local e = r.entities[slot]
  if is_preview(e, character, r.surface) and not e.destroy() then return end
  r.entities[slot] = nil
end

function rooms.clear(character)
  local r = rooms.current(character)
  if r then
    for slot in pairs(r.entities) do rooms.remove_one(character, slot) end
  end
end

return rooms
