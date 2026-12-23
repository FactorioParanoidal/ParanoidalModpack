-- Square grid shared by the labyrinth and Yggdrasil. Only the open passages
-- belong to a site. Keep their string keys compatible with existing saves.
local M = {}

function M.edge(i1, j1, i2, j2)
  if i2 < i1 or j2 < j1 then i1, j1, i2, j2 = i2, j2, i1, j1 end
  if i2 == i1 + 1 then return "h:" .. i1 .. ":" .. j1 end
  return "v:" .. i1 .. ":" .. j1
end

-- The geometry and traversal order are constant for each maze size. Share
-- them between generation, distance queries and repeated wall-shift searches.
local grids = {}
local function grid(n)
  if grids[n] then return grids[n] end
  local cells = {}
  for i = 0, n - 1 do
    for j = 0, n - 1 do
      local adj = {}
      if i + 1 < n then adj[#adj + 1] = { i + 1, j } end
      if i > 0 then adj[#adj + 1] = { i - 1, j } end
      if j + 1 < n then adj[#adj + 1] = { i, j + 1 } end
      if j > 0 then adj[#adj + 1] = { i, j - 1 } end
      for _, nb in ipairs(adj) do
        nb.id = nb[1] * n + nb[2]
        nb.edge = M.edge(i, j, nb[1], nb[2])
      end
      cells[i * n + j] = adj
    end
  end
  grids[n] = cells
  return cells
end

---Read-only neighbours, in east, west, south, north order.
function M.neighbours(n, i, j) return grid(n)[i * n + j] end

---Perfect maze by an iterative backtracker; `blocked(i, j)` cells are left out.
function M.generate(n, rng, start, blocked)
  local cells = grid(n)
  local first = start[1] * n + start[2]
  local open, seen, stack, options = {}, { [first] = true }, { first }, {}
  while #stack > 0 do
    local count = 0
    for _, nb in ipairs(cells[stack[#stack]]) do
      if not seen[nb.id] and not (blocked and blocked(nb[1], nb[2])) then
        count = count + 1
        options[count] = nb
      end
    end
    if count == 0 then
      stack[#stack] = nil
    else
      local nb = options[rng.next(1, count)]
      open[nb.edge], seen[nb.id] = true, true
      stack[#stack + 1] = nb.id
    end
  end
  return open
end

---Extra passages. Visit each edge once; keep the generator's draw order.
function M.loops(n, open, rng, chance, blocked)
  local cells = grid(n)
  for i = 0, n - 1 do
    for j = 0, n - 1 do
      if not (blocked and blocked(i, j)) then
        local id = i * n + j
        for _, nb in ipairs(cells[id]) do
          if nb.id > id and not (blocked and blocked(nb[1], nb[2])) and rng.next() < chance then
            open[nb.edge] = true
          end
        end
      end
    end
  end
end

---Shortest paths over open passages. With a goal, stop on first discovery
---and retain the incoming edges instead of allocating coordinate pairs.
local function search(n, open, first, goal, door1, door2)
  local cells = grid(n)
  local queue, head = { first }, 1
  local seen, via = { [first] = 0 }, goal and {}
  while head <= #queue do
    local id = queue[head]
    head = head + 1
    for _, nb in ipairs(cells[id]) do
      local k, edge = nb.id, nb.edge
      if seen[k] == nil and open[edge] and edge ~= door1 and edge ~= door2 then
        if via then
          seen[k], via[k] = id, edge
          if k == goal then
            local path = {}
            while k ~= first do
              path[#path + 1] = via[k]
              k = seen[k]
            end
            return path
          end
        else
          seen[k] = seen[id] + 1
        end
        queue[#queue + 1] = k
      end
    end
  end
  if not via then return seen, #queue end
end

function M.distances(n, open, from)
  local dist = search(n, open, from[1] * n + from[2])
  return dist
end

---Paths for a proposed opening use the current graph, not the new edge.
function M.path(n, open, first, goal, door1, door2)
  if first == goal then return {} end
  return search(n, open, first, goal, door1, door2)
end

function M.degree(n, open, i, j)
  local d = 0
  for _, nb in ipairs(M.neighbours(n, i, j)) do
    if open[nb.edge] then d = d + 1 end
  end
  return d
end

function M.reach(n, open, from)
  local _, count = search(n, open, from[1] * n + from[2])
  return count
end

return M
