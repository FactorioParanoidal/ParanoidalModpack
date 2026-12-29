-- Visualization state and drawing. No event registration and no LuaPlayer access here: control.lua
-- translates player actions into calls of this module.

local protos = require("__PipeVisualizer-Updated-reforged__.scripts.protos")

local core = {}
local EMPTY = {} -- read-only fallback for absent connection and line lists

local MAX_ORDER = protos.MAX_ORDER
local DEFAULT_COLOR = protos.DEFAULT_COLOR
local DEFAULT_SYSTEM = { color = DEFAULT_COLOR, order = MAX_ORDER }
local palette = protos.palette
local fluid_color = protos.fluid_color
local fluid_order = protos.fluid_order
local info_of = protos.info

local floor = math.floor
local bor = bit32.bor

local NORTH, EAST, SOUTH, WEST =
  defines.direction.north, defines.direction.east, defines.direction.south, defines.direction.west
local DIR_BIT = { [NORTH] = 1, [EAST] = 2, [SOUTH] = 4, [WEST] = 8 }
local ORIENTATION = { [NORTH] = 0, [EAST] = 0.25, [SOUTH] = 0.5, [WEST] = 0.75 }
local OPPOSITE = { [NORTH] = SOUTH, [EAST] = WEST, [SOUTH] = NORTH, [WEST] = EAST }
local PIPE_SPRITE, PIPE_CHART_SPRITE = {}, {}
for mask = 0, 15 do
  PIPE_SPRITE[mask] = "pv-pipe-connections-" .. mask
  PIPE_CHART_SPRITE[mask] = "pv-pipe-connections-" .. mask .. "-chart"
end
local ARROW_SPRITE = {
  input = "pv-fluid-arrow-input",
  output = "pv-fluid-arrow-output",
  ["input-output"] = "pv-fluid-arrow-input-output",
}

-- Underground dashes repeat the former per-tile sprite: two 0.1875-tile dashes per tile, centred
-- 0.25 tile from the tile centre, between the two pipe-to-ground ends. On the map the former sprites
-- were 4x larger and overlapped into one dash per tile.
local UG_DASH, UG_GAP, UG_INSET = 0.1875, 0.3125, 0.65625
local UG_MAP_DASH, UG_MAP_GAP, UG_MAP_OUTSET = 0.75, 0.25, 0.375

-- Reused argument tables: the API copies them, so one table per kind avoids allocations.
local box_target, pipe_target, arrow_target = { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }
local box_args = { sprite = "pv-entity-box", render_layer = "192", target = box_target, x_scale = 1, y_scale = 1 }
local box_map_args = {
  sprite = "pv-entity-box", render_layer = "arrow", render_mode = "chart", target = box_target, x_scale = 1, y_scale = 1,
}
local pipe_args = { render_layer = "194", target = pipe_target, x_scale = 1, y_scale = 1 }
local pipe_map_args = { render_layer = "arrow", render_mode = "chart", target = pipe_target, x_scale = 1, y_scale = 1 }
local arrow_args = { render_layer = "195", target = arrow_target, orientation = 0 }
local arrow_map_args = {
  render_layer = "arrow", render_mode = "chart", target = arrow_target, orientation = 0, x_scale = 4, y_scale = 4,
}
local line_from, line_to, map_from, map_to = { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }
local line_args = { width = 5, from = line_from, to = line_to, dash_length = UG_DASH, gap_length = UG_GAP }
local line_map_args = {
  width = 24, from = map_from, to = map_to, dash_length = UG_MAP_DASH, gap_length = UG_MAP_GAP, render_mode = "chart",
}
local scan_area = { left_top = { x = 0, y = 0 }, right_bottom = { x = 0, y = 0 } }
local scan_filter = { area = scan_area, name = protos.fluid_name_list, force = 0 }

--- Called when the set of needed event handlers may have changed. Set by control.lua.
local notify = function() end

--- @param fn fun()
function core.set_notify(fn)
  notify = fn
end

-- State ------------------------------------------------------------------------------------------

--- @class PvSystem
--- @field color Color
--- @field order integer Lower wins when an entity belongs to several systems.
--- @field hover boolean Shown by mouse-over (removed when the cursor leaves) rather than pinned.
--- @field members table<uint, true>? Units drawn for this system (systems mode only).
--- @field seed LuaEntity? An actual segment owner, also before the first draw.
--- @field seed_index uint? Its fluid storage, not the position of a pump in a selection.

--- @class PvRecord
--- @field entity LuaEntity
--- @field surface uint
--- @field shape LuaRenderObject
--- @field map LuaRenderObject?
--- @field mask integer? Pipe connection mask.
--- @field segs table<uint, true|integer>? Segment -> local storage index, or true for indirect and legacy membership.
--- @field objs table? Arrows (legacy records may also contain dashes): per system lists in systems mode, one flat list in the overlay.
--- @field lines table? Underground connections by local fluidbox/port, indexed at both ends.
--- @field chunk integer? Overlay chunk key.

--- @class PvOverlay
--- @field surface uint
--- @field surf LuaSurface
--- @field force uint
--- @field kx integer Half width in chunks (excluding the centre chunk).
--- @field ky integer
--- @field cx integer? Centre chunk.
--- @field cy integer?
--- @field background LuaRenderObject
--- @field map_background LuaRenderObject?
--- @field chunks table<integer, table> Scanned chunks -> unit slots (sparse after trimming).
--- @field fluid_samples table<integer, PvSystem>? Shared display records by fluid order.
--- @field sq integer[] Chunks waiting for a scan.
--- @field sfirst integer
--- @field slast integer
--- @field rq integer[] Chunks waiting for removal.
--- @field rfirst integer
--- @field rlast integer
--- @field rindex integer? Next unit of the partially retired chunk at rq[rfirst].
--- @field rmark table<integer, true>

--- @class PvViewer
--- @field index uint
--- @field players uint[]? Render visibility.
--- @field mode "systems"|"overlay"|nil
--- @field systems table<uint, PvSystem>
--- @field entities table<uint, PvRecord>
--- @field qe LuaEntity[] Queue of entities to draw.
--- @field qu uint[] Their units.
--- @field qfirst integer
--- @field qlast integer
--- @field queued table<uint, true|integer> Queued units (overlay: their chunk key).
--- @field redraw table<uint, true> Queued units to draw from scratch.
--- @field next_color integer
--- @field overlay PvOverlay?
--- @field mouseover boolean
--- @field by_system boolean
--- @field show_map boolean
--- @field color_pumps boolean

function core.init()
  storage.viewers = storage.viewers or {}
  storage.active = storage.active or {}
  storage.blacklist = storage.blacklist or {}
  storage.pipelist = storage.pipelist or {}
  storage.complexlist = storage.complexlist or {}
end

--- @param index uint
--- @return PvViewer
function core.viewer(index)
  local V = storage.viewers[index]
  if not V then
    V = {
      index = index,
      players = { index },
      systems = {},
      entities = {},
      qe = {},
      qu = {},
      qfirst = 1,
      qlast = 0,
      queued = {},
      redraw = {},
      next_color = 0,
      mouseover = false,
      by_system = false,
      show_map = true,
      color_pumps = true,
    }
    storage.viewers[index] = V
  end
  return V
end

--- @param V PvViewer
local function activate(V)
  local active = storage.active
  if not active[V.index] then
    active[V.index] = true
    notify()
  end
end

--- @param V PvViewer
--- @param mode "systems"|"overlay"|nil
local function set_mode(V, mode)
  if V.mode ~= mode then
    V.mode = mode
    notify()
  end
end

--- @param V PvViewer
--- @param entity LuaEntity
--- @param unit uint
--- @param tag true|integer
local function push(V, entity, unit, tag)
  local last = V.qlast + 1
  V.qlast = last
  V.qe[last] = entity
  V.qu[last] = unit
  V.queued[unit] = tag
  activate(V)
end

--- Queues an entity to be drawn from scratch.
--- @param V PvViewer
--- @param entity LuaEntity
--- @param unit uint
--- @param tag true|integer
local function push_redraw(V, entity, unit, tag)
  V.redraw[unit] = true
  if V.queued[unit] then
    -- Keep the queue position but transfer ownership when the unit moved.
    V.queued[unit] = tag
  else
    push(V, entity, unit, tag)
  end
end

--- @param list LuaRenderObject[]
local function destroy_list(list)
  for i = 1, #list do
    list[i].destroy()
  end
end

--- @param rec PvRecord
local function destroy_objects(V, rec)
  for port, line in pairs(rec.lines or EMPTY) do
    local peer = V.entities[line.peer]
    if peer and peer.lines then
      local reverse = peer.lines[line.port]
      if reverse and reverse.world == line.world then peer.lines[line.port] = nil end
    end
    if line.world.valid then line.world.destroy() end
    if line.map and line.map.valid then line.map.destroy() end
    rec.lines[port] = nil
  end
  rec.shape.destroy()
  local map = rec.map
  if map then
    map.destroy()
  end
  local objs = rec.objs
  if objs then
    if rec.segs then
      for _, list in pairs(objs) do
        destroy_list(list)
      end
    else
      destroy_list(objs)
    end
  end
end

--- @param V PvViewer
--- @param unit uint
--- @param rec PvRecord
local function remove_record(V, unit, rec)
  destroy_objects(V, rec)
  local segs = rec.segs
  if segs then
    local systems = V.systems
    for seg in pairs(segs) do
      local sys = systems[seg]
      if sys then
        sys.members[unit] = nil
      end
    end
  end
  V.entities[unit] = nil
end

--- @param V PvViewer
local function reset_queue(V)
  V.qe, V.qu, V.qfirst, V.qlast, V.queued, V.redraw = {}, {}, 1, 0, {}, {}
end

--- Forgets the state without destroying render objects (after rendering.clear).
--- @param V PvViewer
function core.forget_all(V)
  V.entities = {}
  V.systems = {}
  V.next_color = 0
  V.overlay = nil
  V.mode = nil
  reset_queue(V)
end

--- The mod-wide engine clear is safe only when this viewer owns every drawing.
local function can_clear_in_bulk(V)
  for _, other in pairs(storage.viewers) do
    if other ~= V and (other.overlay or next(other.entities)) then
      return false
    end
  end
  return true
end

--- Removes everything drawn for the viewer, including the overlay.
--- @param V PvViewer
function core.clear_all(V)
  local O = V.overlay
  if O or next(V.entities) then
    if can_clear_in_bulk(V) then
      rendering.clear(script.mod_name)
    else
      for _, rec in pairs(V.entities) do
        destroy_objects(V, rec)
      end
      if O then
        O.background.destroy()
        if O.map_background then O.map_background.destroy() end
      end
    end
  end
  core.forget_all(V)
  storage.active[V.index] = nil
  notify()
end

--- Factorio 2.1: get_fluid_segment_id errors for a fluid box outside any segment (pumps); 2.0 returned nil.
--- @param entity LuaEntity
--- @param index uint
--- @return uint?
local function segment_at(entity, index)
  if entity.has_fluid_segment(index) then
    return entity.get_fluid_segment_id(index)
  end
  return nil
end

-- Callers already have a live entity. Only saved and peer indices need a
-- bounds check; local loops use the current fluids_count of that entity.
local function segment_id(entity, index)
  if index and index > 0 and index <= entity.fluids_count then
    return segment_at(entity, index)
  end
  return nil
end

--- @param V PvViewer
--- @param seg uint
--- @param fb LuaEntity An entity with a fluid box of the segment (Factorio 2.1: LuaFluidBox was removed).
--- @param index uint
--- @param hover boolean?
--- @return PvSystem
local function new_system(V, seg, fb, index, hover)
  local color, order = DEFAULT_COLOR, MAX_ORDER
  if V.by_system then
    local n = V.next_color + 1
    V.next_color = n
    color, order = palette[(n - 1) % #palette + 1], n
  else
    local fluid = fb.get_fluid_segment_fluid(index)
    local name = fluid and fluid.name
    if name then
      color, order = fluid_color[name] or DEFAULT_COLOR, fluid_order[name] or MAX_ORDER
    end
  end
  -- Each overlay remembers the original sample of every segment across pans.
  -- Only its fluid-mode records are immutable and can share the same order.
  local samples
  if V.mode == "overlay" and not V.by_system then
    samples = V.overlay.fluid_samples
    if not samples then
      samples = {}
      V.overlay.fluid_samples = samples
    end
    local cached = samples[order]
    if cached then
      -- Compare values, not table identity: prototype colours are rebuilt on load.
      local c = cached.color
      if c.r == color.r and c.g == color.g and c.b == color.b and c.a == color.a then
        V.systems[seg] = cached
        return cached
      end
    end
  end
  local sys = { color = color, order = order, hover = hover or false }
  if samples then
    samples[order] = sys
  elseif V.mode ~= "overlay" then
    sys.members = {}
    sys.seed, sys.seed_index = fb, index
  end
  V.systems[seg] = sys
  return sys
end

--- Collects the fluid segments an entity touches: the segments of its fluidboxes and, for fluidboxes
--- outside any segment (pumps), the segments on the other side of their connections.
--- @param entity LuaEntity
--- @param fbs table<uint, LuaEntity> Out: segment -> an entity with a fluidbox of it.
--- @param idxs table<uint, uint> Out: segment -> that fluidbox index.
--- @return boolean found
local function collect_segments(entity, fbs, idxs)
  -- Factorio 2.1: LuaEntity::fluidbox was removed; get_fluid_segment_id errors outside a segment
  local fb = entity
  local found = false
  for i = 1, fb.fluids_count do
    local seg = segment_at(fb, i)
    if seg then
      if not fbs[seg] then
        fbs[seg], idxs[seg], found = fb, i, true
      end
    else
      local conns = fb.get_fluid_box_pipe_connections(i) or EMPTY
      for c = 1, #conns do
        local conn = conns[c]
        local target = conn.target
        if target and target.valid then
          local ti = conn.target_fluidbox_index
          local tseg = segment_id(target, ti)
          if tseg and not fbs[tseg] then
            fbs[tseg], idxs[tseg], found = target, ti, true
          end
        end
      end
    end
  end
  return found
end
core.collect_segments = collect_segments

-- Drawing ----------------------------------------------------------------------------------------

--- @param objs table?
--- @param overlay boolean
--- @param seg uint
--- @param obj LuaRenderObject
--- @return table
local function add_object(objs, overlay, seg, obj)
  if not objs then
    objs = {}
  end
  if overlay then
    objs[#objs + 1] = obj
  else
    local list = objs[seg]
    if not list then
      list = {}
      objs[seg] = list
    end
    list[#list + 1] = obj
  end
  return objs
end

--- Draws an entity, or extends its drawing with systems shown since. In systems mode it also queues
--- neighbours of shown systems that are not drawn yet.
--- @param V PvViewer
--- @param entity LuaEntity
--- @param unit uint
--- @param force boolean? Draw from scratch.
--- @param chunk integer? Overlay chunk key.
local function process(V, entity, unit, force, chunk)
  local entities = V.entities
  local overlay = V.mode == "overlay"
  local rec = entities[unit]
  if rec then
    if force or not rec.shape.valid or (rec.map and not rec.map.valid) or rec.surface ~= entity.surface_index then
      remove_record(V, unit, rec)
      rec = nil
    elseif overlay then
      return
    end
  end
  local info = info_of(entity.name)
  if not info or info.black then
    return
  end
  local fb = entity -- Factorio 2.1: LuaEntity::fluidbox was removed, fluid storages are read on the entity
  local n = fb.fluids_count
  if n == 0 then
    return
  end

  local systems = V.systems
  local queued = V.queued
  local players = V.players
  local show_map = V.show_map
  local is_pipe = info.pipe
  local old = rec and rec.segs
  local objs = rec and rec.objs
  local lines = rec and rec.lines
  local mask = rec and rec.mask or 0
  local surface = overlay and V.overlay.surface or entity.surface_index
  local added = nil
  local ports = old
  local own_segment = false

  for i = 1, n do
    local seg = segment_at(fb, i)
    local conns = nil
    if seg then
      own_segment = true
      if not (old and old[seg]) then
        local sys = systems[seg]
        if not sys and overlay then
          sys = new_system(V, seg, fb, i)
        end
        if sys then
          added = added or {}
          added[seg] = sys
          if not overlay then
            ports = ports or {}
            if not ports[seg] then ports[seg] = i end
          end
          conns = fb.get_fluid_box_pipe_connections(i)
        end
      end
    else
      conns = fb.get_fluid_box_pipe_connections(i)
    end

    if conns then
      for c = 1, #conns do
        local conn = conns[c]
        local target = conn.target
        if target and target.valid then
          local s, sys = seg, nil
          if s then
            sys = added[s]
          else
            local ti = conn.target_fluidbox_index
            s = segment_id(target, ti)
            if s and not (old and old[s]) then
              sys = systems[s]
              if not sys and overlay then
                sys = new_system(V, s, target, ti)
              end
              if sys then
                added = added or {}
                added[s] = sys
              end
            end
          end

          if sys then
            local oinfo, ounit
            local kind = conn.connection_type
            if kind ~= "linked" then
              local p, t = conn.position, conn.target_position
              local px, py, tx, ty = p.x, p.y, t.x, t.y
              local dir
              if py > ty then
                dir = NORTH
              elseif px < tx then
                dir = EAST
              elseif py < ty then
                dir = SOUTH
              else
                dir = WEST
              end

              if is_pipe then
                mask = bor(mask, DIR_BIT[dir])
              else
                local flow = conn.flow_direction
                local sprite = ARROW_SPRITE[flow]
                if flow ~= "input-output" then
                  oinfo = info_of(target.name)
                  if not (oinfo and oinfo.pipe) then
                    sprite = "pv-fluid-arrow"
                  end
                  if flow == "input" then
                    dir = OPPOSITE[dir]
                  end
                end
                arrow_target.x, arrow_target.y = (px + tx) * 0.5, (py + ty) * 0.5
                local color, orientation = sys.color, ORIENTATION[dir]
                arrow_args.sprite, arrow_args.tint, arrow_args.orientation = sprite, color, orientation
                arrow_args.surface, arrow_args.players = surface, players
                objs = add_object(objs, overlay, s, rendering.draw_sprite(arrow_args))
                if show_map then
                  arrow_map_args.sprite, arrow_map_args.tint, arrow_map_args.orientation = sprite, color, orientation
                  arrow_map_args.surface, arrow_map_args.players = surface, players
                  objs = add_object(objs, overlay, s, rendering.draw_sprite(arrow_map_args))
                end
              end

              if kind == "underground" and conn.target_fluidbox_index and conn.target_pipe_connection_index
                  and target.surface_index == surface then
                -- Drawn once per pair, by the end that is drawn second.
                ounit = target.unit_number
                local orec = ounit and entities[ounit]
                local port = i .. ":" .. c
                local other_port = conn.target_fluidbox_index .. ":" .. conn.target_pipe_connection_index
                if orec and (overlay or orec.segs[s]) and not (lines and lines[port])
                    and not (orec.lines and orec.lines[other_port]) then
                  local pcs = target.get_fluid_box_pipe_connections(conn.target_fluidbox_index)
                  local pc = pcs and pcs[conn.target_pipe_connection_index]
                  local q = pc and pc.target == entity and pc.position
                  if q then
                    local dx, dy = q.x - px, q.y - py
                    local len = math.sqrt(dx * dx + dy * dy)
                    if len >= 2 then
                      local ux, uy = dx / len, dy / len
                      local color = sys.color
                      line_from.x, line_from.y = px + ux * UG_INSET, py + uy * UG_INSET
                      line_to.x, line_to.y = q.x - ux * UG_INSET, q.y - uy * UG_INSET
                      line_args.color, line_args.surface, line_args.players = color, surface, players
                      local world, map = rendering.draw_line(line_args), nil
                      if show_map then
                        map_from.x, map_from.y = px - ux * UG_MAP_OUTSET, py - uy * UG_MAP_OUTSET
                        map_to.x, map_to.y = q.x + ux * UG_MAP_OUTSET, q.y + uy * UG_MAP_OUTSET
                        line_map_args.color, line_map_args.surface, line_map_args.players = color, surface, players
                        map = rendering.draw_line(line_map_args)
                      end
                      lines = lines or {}
                      orec.lines = orec.lines or {}
                      lines[port] = {peer=ounit, port=other_port, world=world, map=map}
                      orec.lines[other_port] = {peer=unit, port=port, world=world, map=map}
                    end
                  end
                end
              end
            end

            if not overlay then
              ounit = ounit or target.unit_number
              if ounit and not queued[ounit] then
                local orec = entities[ounit]
                if not (orec and orec.segs[s]) then
                  if oinfo == nil then oinfo = info_of(target.name) end
                  if oinfo and not oinfo.black then
                    push(V, target, ounit, true)
                  end
                end
              end
            end
          end
        end
      end
    end
  end

  if not added then
    if rec or not overlay then
      return
    end
  end

  -- Main colour: the system with the lowest order. Entities outside every segment (pumps) are grey
  -- unless the player enabled coloured pumps.
  local best = DEFAULT_SYSTEM
  if own_segment or V.color_pumps then
    if added then
      for _, sys in pairs(added) do
        if sys.order < best.order then
          best = sys
        end
      end
    end
    if old then
      for seg in pairs(old) do
        local sys = systems[seg]
        if sys and sys.order < best.order then
          best = sys
        end
      end
    end
  end
  local color = best.color

  if rec then
    -- Extension in systems mode.
    rec.shape.color = color
    if rec.map then
      rec.map.color = color
    end
    if is_pipe and mask ~= rec.mask then
      rec.mask = mask
      rec.shape.sprite = PIPE_SPRITE[mask]
      if rec.map then
        rec.map.sprite = PIPE_CHART_SPRITE[mask]
      end
    end
  else
    rec = { entity = entity, surface = surface }
    entities[unit] = rec
    if is_pipe then
      local pos = entity.position
      local w, h = info.w, info.h
      if w ~= h then
        local d = entity.direction
        if d == EAST or d == WEST then
          w, h = h, w
        end
      end
      pipe_target.x, pipe_target.y = pos.x, pos.y
      pipe_args.sprite, pipe_args.tint, pipe_args.x_scale, pipe_args.y_scale = PIPE_SPRITE[mask], color, w, h
      pipe_args.surface, pipe_args.players = surface, players
      rec.shape = rendering.draw_sprite(pipe_args)
      if show_map then
        pipe_map_args.sprite, pipe_map_args.tint, pipe_map_args.x_scale, pipe_map_args.y_scale =
          PIPE_CHART_SPRITE[mask], color, w, h
        pipe_map_args.surface, pipe_map_args.players = surface, players
        rec.map = rendering.draw_sprite(pipe_map_args)
      end
      rec.mask = mask
    else
      local box = entity.selection_box
      local lt, rb = box.left_top, box.right_bottom
      local w, h = math.max(0.01, rb.x - lt.x - 0.2), math.max(0.01, rb.y - lt.y - 0.2)
      box_target.x, box_target.y = (lt.x + rb.x) * 0.5, (lt.y + rb.y) * 0.5
      box_args.tint, box_args.x_scale, box_args.y_scale = color, w, h
      box_args.surface, box_args.players = surface, players
      rec.shape = rendering.draw_sprite(box_args)
      if show_map then
        box_map_args.tint, box_map_args.x_scale, box_map_args.y_scale = color, w, h
        box_map_args.surface, box_map_args.players = surface, players
        rec.map = rendering.draw_sprite(box_map_args)
      end
    end
    if overlay then
      rec.chunk = chunk
    end
  end
  rec.objs = objs
  rec.lines = lines

  if not overlay and added then
    ports = ports or {} -- indirect membership only, e.g. a pump
    rec.segs = ports
    for seg, sys in pairs(added) do
      ports[seg] = ports[seg] or true
      sys.members[unit] = true
    end
  end
end

-- Systems mode -----------------------------------------------------------------------------------

--- Shows the systems of an entity that are not shown yet.
--- @param V PvViewer
--- @param entity LuaEntity
--- @param hover boolean
--- @param fbs table<uint, LuaEntity>? Precomputed collect_segments result.
--- @param idxs table<uint, uint>?
--- @param only uint? Show only this segment.
--- @return boolean added
local function request(V, entity, hover, fbs, idxs, only)
  if V.mode == "overlay" or not (entity and entity.valid) then
    return false
  end
  local unit = entity.unit_number
  if not unit then
    return false
  end
  local info = info_of(entity.name)
  if not info or info.black then
    return false
  end
  if not fbs then
    fbs, idxs = {}, {}
    collect_segments(entity, fbs, idxs)
  end
  local systems = V.systems
  local added = false
  for seg, fb in pairs(fbs) do
    if not systems[seg] and (not only or seg == only) then
      if not added then
        set_mode(V, "systems")
        added = true
      end
      new_system(V, seg, fb, idxs[seg], hover)
    end
  end
  if added and not V.queued[unit] then
    push(V, entity, unit, true)
  end
  return added
end
core.request = request

--- Removes one system; entities that stay in other systems are redrawn.
--- @param V PvViewer
--- @param seg uint
function core.clear_system(V, seg)
  local systems = V.systems
  local sys = systems[seg]
  if not sys then
    return
  end
  systems[seg] = nil
  if not next(systems) then
    core.clear_all(V)
    return
  end
  local entities = V.entities
  for unit in pairs(sys.members) do
    local rec = entities[unit]
    if rec then
      rec.segs[seg] = nil
      local keep = next(rec.segs) ~= nil
      remove_record(V, unit, rec)
      if keep then
        local entity = rec.entity
        if entity.valid then
          push_redraw(V, entity, unit, true)
        end
      end
    end
  end
end

--- @param V PvViewer
function core.clear_hovered(V)
  local hovered, pinned
  for seg, sys in pairs(V.systems) do
    if sys.hover then
      hovered = hovered or {}
      hovered[#hovered + 1] = seg
    else
      pinned = true
    end
  end
  if not hovered then return end
  if not pinned then
    core.clear_all(V)
    return
  end
  for i = 1, #hovered do
    core.clear_system(V, hovered[i])
  end
end

--- Y: pin hovered systems of the entity, else show its systems, else hide them. Nothing selected
--- clears everything.
--- @param V PvViewer
--- @param entity LuaEntity?
function core.toggle_selected(V, entity)
  if V.mode == "overlay" or (entity and not entity.valid) then
    return
  end
  if not entity then
    core.clear_all(V)
    return
  end
  if not entity.unit_number then
    return
  end
  local info = info_of(entity.name)
  if not info or info.black then
    return
  end
  local fbs, idxs = {}, {}
  if not collect_segments(entity, fbs, idxs) then
    return
  end
  local systems = V.systems
  local pinned = false
  for seg in pairs(fbs) do
    local sys = systems[seg]
    if sys and sys.hover then
      sys.hover = false
      pinned = true
    end
  end
  if pinned or request(V, entity, false, fbs, idxs) then
    return
  end
  for seg in pairs(fbs) do
    core.clear_system(V, seg)
  end
end

--- Mouse-over: keeps the hovered systems while the cursor is over their entities or over entities
--- without fluid; removes them on empty ground or on another fluid system.
--- @param V PvViewer
--- @param entity LuaEntity?
function core.hover(V, entity)
  if V.mode == "overlay" or (entity and not entity.valid) then
    return
  end
  if not entity then
    core.clear_hovered(V)
    return
  end
  if not entity.unit_number then
    return
  end
  local info = info_of(entity.name)
  if not info or info.black then
    return
  end
  local fbs, idxs = {}, {}
  if not collect_segments(entity, fbs, idxs) then
    return
  end
  local stale
  for seg, sys in pairs(V.systems) do
    if sys.hover and not fbs[seg] then
      stale = stale or {}
      stale[#stale + 1] = seg
    end
  end
  if stale then
    for i = 1, #stale do
      core.clear_system(V, stale[i])
    end
  end
  request(V, entity, true, fbs, idxs)
end

-- A pin is a selection of fluid storages, not of every port on the machine.
-- Remember an actual segment owner while the queue is still empty of members.
local function save_seed(seeds, entity, index, hover)
  if not (entity and entity.valid and entity.unit_number and index) then return false end
  local info = info_of(entity.name)
  if not info or info.black then return false end
  local current = segment_id(entity, index)
  if not current then return false end
  local earlier = seeds[current]
  if not earlier or (earlier.hover and not hover) then
    seeds[current] = {entity = entity, index = index, hover = hover}
  end
  return true
end

local function save_system(V, seg, sys, seeds, split)
  local found = save_seed(seeds, sys.seed, sys.seed_index, sys.hover)
  if found and not split then return end
  for unit in pairs(sys.members) do
    local rec = V.entities[unit]
    local entity = rec and rec.entity
    if entity and entity.valid then
      local index = rec.segs and rec.segs[seg]
      if type(index) == "number" then
        found = save_seed(seeds, entity, index, sys.hover) or found
      elseif entity.fluids_count == 1 and entity.has_fluid_segment(1) then
        found = save_seed(seeds, entity, 1, sys.hover) or found
      else
        -- Legacy records and indirect pump ports can only be identified by
        -- their original segment. Do not select unrelated fluids as a fallback.
        local fbs, indices = {}, {}
        collect_segments(entity, fbs, indices)
        found = save_seed(seeds, fbs[seg], indices[seg], sys.hover) or found
      end
      if found and not split then return end
    end
  end
  if found then return end
  -- A pre-upgrade save may have a pending pin without any saved seed yet.
  for i = V.qfirst, V.qlast do
    local entity = V.qe[i]
    if entity and entity.valid then
      local fbs, indices = {}, {}
      collect_segments(entity, fbs, indices)
      if save_seed(seeds, fbs[seg], indices[seg], sys.hover) then return end
    end
  end
end

function core.capture_pins(V, include_hover)
  local seeds = {}
  if V.mode == "systems" then
    for seg, sys in pairs(V.systems) do
      if include_hover or not sys.hover then save_system(V, seg, sys, seeds, false) end
    end
  end
  return seeds
end

function core.restore_pins(V, seeds)
  for _, seed in pairs(seeds) do
    local entity, index = seed.entity, seed.index
    local seg = entity.valid and segment_id(entity, index)
    if seg then
      local sys = V.systems[seg]
      if sys then
        if not seed.hover then sys.hover = false end
        push_redraw(V, entity, entity.unit_number, true)
      else
        request(V, entity, seed.hover, {[seg] = entity}, {[seg] = index}, seg)
      end
    end
  end
end

function core.rebuild_systems(V)
  if V.mode ~= "systems" then return end
  local seeds = core.capture_pins(V, true)
  core.clear_all(V)
  core.restore_pins(V, seeds)
end

local function prune_empty(V)
  if V.mode ~= "systems" or V.qfirst <= V.qlast then return end
  for seg, sys in pairs(V.systems) do
    if not next(sys.members) then V.systems[seg] = nil end
  end
  if not next(V.systems) then core.clear_all(V) end
end

-- Overlay ----------------------------------------------------------------------------------------

local function chunk_key(cx, cy)
  return cx * 65536 + cy
end

function core.chunk_at(position)
  return chunk_key(floor(position.x / 32), floor(position.y / 32))
end

local function chunk_xy(key)
  local cx = floor((key + 32768) / 65536)
  return cx, key - cx * 65536
end

--- @param O PvOverlay
local function chunk_visible(O, key)
  local cx, cy = chunk_xy(key)
  return cx >= O.cx - O.kx and cx <= O.cx + O.kx and cy >= O.cy - O.ky and cy <= O.cy + O.ky
end

--- @param V PvViewer
--- @param O PvOverlay
--- @param key integer
local function scan_chunk(V, O, key)
  if O.chunks[key] or not chunk_visible(O, key) then
    return
  end
  local cx, cy = chunk_xy(key)
  local list = {}
  O.chunks[key] = list
  local lt, rb = scan_area.left_top, scan_area.right_bottom
  lt.x, lt.y, rb.x, rb.y = cx * 32, cy * 32, cx * 32 + 32, cy * 32 + 32
  scan_filter.force = O.force
  local found = O.surf.find_entities_filtered(scan_filter)
  local entities, queued = V.entities, V.queued
  for i = 1, #found do
    local entity = found[i]
    local pos = entity.position
    if floor(pos.x / 32) == cx and floor(pos.y / 32) == cy then
      local unit = entity.unit_number
      if unit then
        list[#list + 1] = unit
        local rec = entities[unit]
        if queued[unit] or rec then
          if (rec and rec.chunk ~= key) or (queued[unit] and queued[unit] ~= key) then
            push_redraw(V, entity, unit, key)
          end
        else
          push(V, entity, unit, key)
        end
      end
    end
  end
end

-- A visible chunk can be rebuilt indefinitely without leaving the viewport.
-- Trim its history on growth, not on every mine. Keep the original offsets:
-- retirement must still reach each drawing on the same budget step. Neither
-- caller appends to a chunk while its removal cursor is active. A live unit
-- can move away and return: absence from the viewer does not prove removal.
-- Track additions only; the fixed scan/legacy prefix needs no extra handles.
local function append_unit(V, O, key, unit, entity)
  local list = O.chunks[key]
  local last = list.last or #list
  if not list.refs then
    list.refs, list.trim_at = {}, last + math.max(64, last)
  elseif last >= list.trim_at then
    local kept, first, count = {refs = {}}, {}, 0
    for i, id in pairs(list) do
      if type(i) == "number" then
        local rec, ref = V.entities[id], list.refs[id]
        if not ref or (rec and rec.chunk == key) or ref.valid then
          local previous = first[id]
          if not previous then
            count = count + 1
            kept.refs[id] = ref
          end
          if not previous or i < previous then
            if previous then kept[previous] = nil end
            first[id], kept[i] = i, id
          end
        end
      end
    end
    kept.trim_at = last + math.max(64, count)
    O.chunks[key], list = kept, kept
  end
  list.refs[unit] = entity
  list.last, list[last + 1] = last + 1, unit
end

local function schedule_chunk(O, key)
  if not O.smark then
    O.smark = {}
    for i = O.sfirst, O.slast do O.smark[O.sq[i]] = true end
  end
  if O.smark[key] or O.chunks[key] then return end
  O.smark[key] = true
  O.slast = O.slast + 1
  O.sq[O.slast] = key
end

local function append_edge_span(O, lo, hi, a, b, vertical)
  for i = lo, hi do
    if a then schedule_chunk(O, vertical and chunk_key(a, i) or chunk_key(i, a)) end
    if b then schedule_chunk(O, vertical and chunk_key(b, i) or chunk_key(i, b)) end
  end
end

-- Clip the paired edges against the old view without changing their interleaved order.
-- lo/hi vary along the edges; a/b are their fixed coordinates.
local function append_new_edges(O, lo, hi, a, b, old_lo, old_hi, old_a, old_b, vertical)
  local covered_a = old_a and a >= old_a and a <= old_b
  local covered_b = old_a and b >= old_a and b <= old_b
  if not (covered_a or covered_b) or hi < old_lo or lo > old_hi then
    append_edge_span(O, lo, hi, a, b, vertical)
    return
  end
  if lo < old_lo then append_edge_span(O, lo, old_lo - 1, a, b, vertical) end
  if not (covered_a and covered_b) then
    append_edge_span(O, math.max(lo, old_lo), math.min(hi, old_hi),
      not covered_a and a, not covered_b and b, vertical)
  end
  if hi > old_hi then append_edge_span(O, old_hi + 1, hi, a, b, vertical) end
end

--- Queues chunks of the new view that were not in the old one, nearest first.
--- @param O PvOverlay
local function queue_new_chunks(O, ox1, ox2, oy1, oy2)
  local cx, cy, kx, ky = O.cx, O.cy, O.kx, O.ky
  if not ox1 or cx < ox1 or cx > ox2 or cy < oy1 or cy > oy2 then
    schedule_chunk(O, chunk_key(cx, cy))
  end
  for d = 1, math.max(kx, ky) do
    if d <= ky then
      local w = math.min(d, kx)
      append_new_edges(O, cx - w, cx + w, cy - d, cy + d, ox1, ox2, oy1, oy2, false)
    end
    if d <= kx then
      local h = math.min(d - 1, ky) -- corners belong to the horizontal edges
      append_new_edges(O, cy - h, cy + h, cx - d, cx + d, oy1, oy2, ox1, ox2, true)
    end
  end
end

--- @param V PvViewer
--- @param position MapPosition
function core.overlay_move(V, position)
  local O = V.overlay
  if not O then
    return
  end
  local cx, cy = floor(position.x / 32), floor(position.y / 32)
  if cx == O.cx and cy == O.cy then
    return
  end
  local target = { x = cx * 32 + 16, y = cy * 32 + 16 }
  O.background.target = target
  if O.map_background then
    O.map_background.target = target
  end
  local ox1, ox2, oy1, oy2
  if O.cx then
    ox1, ox2, oy1, oy2 = O.cx - O.kx, O.cx + O.kx, O.cy - O.ky, O.cy + O.ky
  end
  O.cx, O.cy = cx, cy
  -- A distant jump has no overlap with the old window. Discard its unscanned
  -- backlog; for long continuous pans rebase only once it exceeds two views.
  if ox1 and (cx + O.kx < ox1 or cx - O.kx > ox2 or cy + O.ky < oy1 or cy - O.ky > oy2
      or O.slast - O.sfirst + 1 > 2 * (2 * O.kx + 1) * (2 * O.ky + 1)) then
    O.sq, O.smark, O.sfirst, O.slast = {}, {}, 1, 0
    ox1, ox2, oy1, oy2 = nil, nil, nil, nil
  end
  local rq, rmark = O.rq, O.rmark
  for key in pairs(O.chunks) do
    if not rmark[key] and not chunk_visible(O, key) then
      rmark[key] = true
      local last = O.rlast + 1
      O.rlast = last
      rq[last] = key
    end
  end
  queue_new_chunks(O, ox1, ox2, oy1, oy2)
  activate(V)
end

--- Opens the overlay: a dark background and every fluid entity of the force within w x h tiles
--- around the position (both multiples of 64 plus 32, so the view is whole chunks).
--- @param V PvViewer
--- @param surface LuaSurface
--- @param position MapPosition
--- @param w integer
--- @param h integer
--- @param force uint
--- @param opacity number
function core.overlay_open(V, surface, position, w, h, force, opacity)
  core.clear_all(V)
  local tint = { r = 0, g = 0, b = 0, a = opacity }
  local background = rendering.draw_sprite({
    sprite = "pv-overlay-box",
    tint = tint,
    render_layer = "191",
    target = position,
    surface = surface,
    players = V.players,
    x_scale = w,
    y_scale = h,
  })
  local map_background = nil
  if V.show_map then
    map_background = rendering.draw_sprite({
      sprite = "pv-overlay-box",
      tint = tint,
      render_layer = "arrow",
      render_mode = "chart",
      target = position,
      surface = surface,
      players = V.players,
      x_scale = w,
      y_scale = h,
    })
  end
  V.overlay = {
    surface = surface.index,
    surf = surface,
    force = force,
    kx = (w - 32) / 64,
    ky = (h - 32) / 64,
    background = background,
    map_background = map_background,
    chunks = {},
    sq = {}, smark = {},
    sfirst = 1,
    slast = 0,
    rq = {},
    rfirst = 1,
    rlast = 0,
    rmark = {},
  }
  set_mode(V, "overlay")
  core.overlay_move(V, position)
end

--- Bound both removal queue entries and unit-list entries visited (not render handles).
--- @param V PvViewer
--- @param O PvOverlay
--- @param budget integer
local function remove_chunks(V, O, budget)
  local rq, entities = O.rq, V.entities
  local chunks_left = budget
  while chunks_left > 0 and budget > 0 and O.rfirst <= O.rlast do
    chunks_left = chunks_left - 1
    local first = O.rfirst
    local key = rq[first]
    local list = O.chunks[key]
    local visible = chunk_visible(O, key)
    if list and (O.rindex or not visible) then
      local start = O.rindex or 1
      local size = list.last or #list
      local last = math.min(size, start + budget - 1)
      for i = start, last do
        local unit = list[i]
        local rec = unit and entities[unit]
        if rec and rec.chunk == key then remove_record(V, unit, rec) end
      end
      if last < size then
        O.rindex = last + 1
        return
      end
      budget = budget - (last - start + 1)
      O.chunks[key] = nil
      if visible then
        -- We came back mid-removal: rebuild the whole chunk, including the removed prefix.
        schedule_chunk(O, key)
      end
    end
    O.rindex, O.rmark[key], rq[first] = nil, nil, nil
    O.rfirst = first + 1
  end
end

-- Work loop --------------------------------------------------------------------------------------

--- Runs queued work for one viewer.
--- @param V PvViewer
--- @param budget integer Entities to draw this tick.
--- @return boolean more Work remains.
function core.work(V, budget)
  local O = V.overlay
  if O and O.rfirst <= O.rlast then
    remove_chunks(V, O, budget * 8)
  end
  local qe, qu, queued, redraw = V.qe, V.qu, V.queued, V.redraw
  while budget > 0 do
    local first = V.qfirst
    if first <= V.qlast then
      local entity, unit = qe[first], qu[first]
      qe[first], qu[first] = nil, nil
      V.qfirst = first + 1
      local tag = queued[unit]
      queued[unit] = nil
      local force = redraw[unit]
      redraw[unit] = nil
      if O then
        local key = entity.valid and entity.surface_index == O.surface and entity.force_index == O.force
          and core.chunk_at(entity.position)
        local rec = V.entities[unit]
        if rec and rec.chunk ~= key then remove_record(V, unit, rec); rec = nil end
        if key and O.chunks[key] and chunk_visible(O, key) and not (O.rindex and O.rq[O.rfirst] == key) then
          if tag ~= key and not rec then append_unit(V, O, key, unit, entity) end
          process(V, entity, unit, force or tag ~= key, key)
        end
      elseif entity.valid then
        process(V, entity, unit, force)
      end
      budget = budget - 1
    elseif O and O.sfirst <= O.slast then
      local key = O.sq[O.sfirst]
      O.sq[O.sfirst] = nil
      if O.smark then O.smark[key] = nil end
      O.sfirst = O.sfirst + 1
      scan_chunk(V, O, key)
      budget = budget - 1
    else
      break
    end
  end
  if V.qfirst > V.qlast then
    V.qfirst, V.qlast = 1, 0
    if not O then prune_empty(V) end
  end
  if O then
    if O.sfirst > O.slast then O.sfirst, O.slast = 1, 0 end
    if O.rfirst > O.rlast then O.rfirst, O.rlast = 1, 0 end
  end
  return V.qfirst <= V.qlast or (O ~= nil and (O.sfirst <= O.slast or O.rfirst <= O.rlast))
end

-- Changes in the world ---------------------------------------------------------------------------

--- An entity is about to be removed: drop its drawing.
--- @param V PvViewer
--- @param unit uint
function core.forget(V, unit)
  local rec = V.entities[unit]
  if rec then
    remove_record(V, unit, rec)
    if rec.segs and V.qfirst > V.qlast then
      for seg in pairs(rec.segs) do
        local sys = V.systems[seg]
        if sys and not next(sys.members) then V.systems[seg] = nil end
      end
      if not next(V.systems) then core.clear_all(V) end
    end
  end
end

-- Old saves mixed line handles with arrows on only one end. Redraw their owners through the
-- existing queue so pending scans, selections, and unaffected drawings are not discarded.
function core.upgrade_line_owners(V)
  for unit, rec in pairs(V.entities) do
    if rec.ug then
      if rec.entity.valid then
        push_redraw(V, rec.entity, unit, rec.chunk or true)
      else
        remove_record(V, unit, rec)
      end
    end
  end
end

function core.previous_pipe_neighbours(V, unit, enqueue)
  local rec = V.entities[unit]
  if rec and rec.lines then
    for _, line in pairs(rec.lines) do
      local peer = V.entities[line.peer]
      if peer and peer.entity.valid then enqueue(peer.entity, false) end
    end
  end
end

--- Refresh an entity already matched to the overlay's surface and force by the caller.
--- @param V PvViewer
--- @param entity LuaEntity
--- @param key integer
function core.refresh_overlay(V, entity, key)
  local unit = entity.unit_number
  local O = V.overlay
  local list = O.chunks[key]
  -- Do not redraw behind the removal cursor. A returning visible chunk gets a fresh scan.
  if not unit then return end
  local rec = V.entities[unit]
  if rec and rec.chunk ~= key then remove_record(V, unit, rec); rec = nil end
  if not list or not chunk_visible(O, key) or (O.rindex and O.rq[O.rfirst] == key) then return end
  if not rec and V.queued[unit] ~= key then append_unit(V, O, key, unit, entity) end
  push_redraw(V, entity, unit, key)
end

--- Refresh a shown system after building, rotation or removal of a neighbour.
--- @param V PvViewer
--- @param entity LuaEntity
--- @param get_segments function? Read-only snapshot shared by system viewers of this refresh batch.
function core.refresh_systems(V, entity, get_segments)
  local unit = entity.unit_number
  if not unit or V.mode ~= "systems" then return end
  local fbs, idxs
  if get_segments then
    fbs, idxs = get_segments(entity, unit)
  else
    fbs, idxs = {}, {}
    collect_segments(entity, fbs, idxs)
  end
  local rec = V.entities[unit]
  if rec then
    local changed = nil
    for seg in pairs(rec.segs) do
      if not fbs[seg] then
        changed = changed or {}
        changed[#changed + 1] = seg
      end
    end
    if changed then
      -- Collect every surviving branch before clear_system removes shared
      -- machine records. A pinned branch wins over a hovered one on merge.
      local seeds = {}
      for i = 1, #changed do
        local seg = changed[i]
        local sys = V.systems[seg]
        if sys then save_system(V, seg, sys, seeds, true) end
      end
      for i = 1, #changed do core.clear_system(V, changed[i]) end
      core.restore_pins(V, seeds)
    else
      push_redraw(V, entity, unit, true)
    end
  elseif not V.queued[unit] then
    for seg in pairs(fbs) do
      if V.systems[seg] then
        push(V, entity, unit, true)
        break
      end
    end
  end
end

--- A surface was deleted: its render objects are gone.
--- @param V PvViewer
--- @param surface_index uint
function core.drop_surface(V, surface_index)
  if V.overlay and V.overlay.surface == surface_index then
    core.clear_all(V)
    return
  end
  for unit, rec in pairs(V.entities) do
    if rec.surface == surface_index then
      remove_record(V, unit, rec)
    end
  end
  prune_empty(V)
end

return core
