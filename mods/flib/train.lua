--- Functions for working with trains.
--- ```lua
--- local flib_train = require("__flib__.train")
--- ```
--- @class flib_train
local flib_train = {}

local table = table

--- Get the main locomotive in a given train.
--- @param train LuaTrain
--- @return LuaEntity? locomotive The primary locomotive entity or `nil` when no locomotive was found
function flib_train.get_main_locomotive(train)
  if not train or not train.valid then return end
  local locos = train.locomotives
  return locos.front_movers[1] or locos.back_movers[1]
end

--- Get the backer_name of the main locomotive in a given train.
--- @param train LuaTrain
--- @return string? backer_name The backer_name of the primary locomotive or `nil` when no locomotive was found
function flib_train.get_backer_name(train)
  local loco = flib_train.get_main_locomotive(train)
  return loco and loco.backer_name
end

--- Rotate a single carriage of a train.
--- @param entity LuaEntity
--- @return boolean rotated `true` when rotation was successful.
function flib_train.rotate_carriage(entity)
  if not entity.valid then return false end
  local back, front = defines.rail_direction.back, defines.rail_direction.front
  local disconnected_back = entity.disconnect_rolling_stock(back)
  if not entity.valid then return false end
  local disconnected_front = entity.disconnect_rolling_stock(front)
  if not entity.valid then return false end
  local rotated = entity.rotate({})
  -- A refused rotation leaves the couplers on their original sides. Always
  -- try both connections, even if rotation or the first connection failed.
  if rotated then back, front = front, back end
  local back_ok = not disconnected_back or (entity.valid and entity.connect_rolling_stock(back))
  local front_ok = not disconnected_front or (entity.valid and entity.connect_rolling_stock(front))
  return rotated and back_ok and front_ok
end

local wagon_codes = { ["cargo-wagon"] = "C", ["fluid-wagon"] = "F", ["artillery-wagon"] = "A" }

--- Create a string representing train composition, and return a count of locomotives and wagons in the train.
--- - `<L<`, `>L>`: Locomotives
--- - `C`: Cargo wagon
--- - `F`: Fluid wagon
--- - `A`: Artillery wagon
--- @param train LuaTrain
--- @return string? composition The composition string, or `nil` if the train was invalid.
--- @return TrainCompositionCounts?
function flib_train.get_composition_string(train)
  if train and train.valid then
    local carriages = train.carriages
    local string_table = {}
    local locos, forward = train.locomotives, {}
    for _, loco in ipairs(locos.front_movers) do forward[loco.unit_number] = true end
    for i, carriage in ipairs(carriages) do
      local kind = carriage.type
      if kind == "locomotive" then
        string_table[i] = forward[carriage.unit_number] and "<L<" or ">L>"
      else
        string_table[i] = wagon_codes[kind] or "?"
      end
    end
    local front, back = #locos.front_movers, #locos.back_movers
    return table.concat(string_table), {
      total = #carriages,
      wagons = #carriages - front - back,
      front_movers = front,
      back_movers = back,
    }
  end
end

--- Open train GUI for one player.
--- @param player_index number
--- @param train LuaTrain
--- @return boolean `true` if the GUI was opened.
function flib_train.open_gui(player_index, train)
  local player = game.get_player(player_index)
  local loco = player and flib_train.get_main_locomotive(train)
  if not loco or not loco.valid then return false end
  player.opened = loco
  return player.opened == loco
end

return flib_train

--- @class TrainCompositionCounts
--- @field total number The total number of rolling stocks in the train.
--- @field wagons number The number of wagons in the train.
--- @field front_movers number The number of front-facing locomotives in the train.
--- @field back_movers number The number of back-facing locomotives in the train.
