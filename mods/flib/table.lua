--- Additional utilities for working with tables. For arrays, see the `array` module.
--- ```lua
--- local flib_table: = require("__flib__.table")
--- ```
--- @class flib_table
local flib_table = {}

--- Checks that the predicate is true for all values of the table.
--- @generic K, V
--- @param tbl table<K, V>
--- @param predicate fun(value: V, key: K): boolean
--- @return boolean
function flib_table.all_of(tbl, predicate)
  for k, v in pairs(tbl) do
    if not predicate(v, k) then
      return false
    end
  end
  return true
end

--- Checks that the predicate is true at least one entry of the table.
--- @generic K, V
--- @param tbl table<K, V>
--- @param predicate fun(value: V, key: K): boolean
--- @return boolean
function flib_table.any_of(tbl, predicate)
  for k, v in pairs(tbl) do
    if predicate(v, k) then
      return true
    end
  end
  return false
end

local function equal(left, right, active)
  if left == right then return true end
  if type(left) ~= "table" or type(right) ~= "table" then return false end
  if active[left] then return active[left] == right end
  active[left] = right
  for key, value in pairs(left) do
    local other = right[key]
    if value ~= other and not equal(value, other, active) then return false end
  end
  for key in pairs(right) do
    if left[key] == nil then return false end
  end
  active[left] = nil
  return true
end

--- Recursively compares two tables for inner equality. Does not compare metatables.
--- @generic T: table
--- @param tbl1 T
--- @param tbl2 T
--- @return boolean
function flib_table.deep_compare(tbl1, tbl2)
  return tbl1 == tbl2 or equal(tbl1, tbl2, {})
end

local function copy(value, seen)
  if type(value) ~= "table" then return value end
  if seen[value] then return seen[value] end
  local result = {}
  seen[value] = result
  for k, v in pairs(value) do result[copy(k, seen)] = copy(v, seen) end
  return setmetatable(result, getmetatable(value))
end

--- Recursively copies the contents of a table into a new table. Does not create new copies of Factorio objects.
--- @generic T
--- @param tbl T
--- @return T
function flib_table.deep_copy(tbl)
  return copy(tbl, {})
end

-- Only the result is mutated. Reuse its branches instead of recursively
-- recopying all earlier inputs for every overlapping key. Back edges refer
-- to the destination of the current merge, not a second copy of the root.
local function merge_into(output, source, seen)
  seen[source] = output
  for key, value in pairs(source) do
    local previous = rawget(output, key)
    if type(value) == "table" and type(previous) == "table" and not seen[value] then
      merge_into(previous, value, seen)
    else
      rawset(output, key, copy(value, seen))
    end
  end
end

--- Recursively merges two or more tables.
---
--- Values from earlier tables are overwritten by values from later tables, unless both values are tables, in which case
--- they are recursively merged.
---
--- Non-merged tables are deep-copied, so the result is brand-new.
---
--- ### Examples
---
--- ```lua
--- local tbl = {foo = "bar"}
--- log(tbl.foo) -- logs "bar"
--- log (tbl.bar) -- errors (key is nil)
--- tbl = table.merge{tbl, {foo = "baz", set = 3}}
--- log(tbl.foo) -- logs "baz"
--- log(tbl.set) -- logs "3"
--- ```
--- @generic K, V
--- @param tables table<K, V>[] An array of tables to merge.
--- @return table<K, V>
function flib_table.deep_merge(tables)
  local output = {}
  for _, tbl in ipairs(tables) do merge_into(output, tbl, {}) end
  return output
end

--- Finds the first key of the given element in the table. The search order is determined by the `pairs()` function.
---
--- ### Examples
---
--- ```lua
--- local tbl = {"foo", "bar"}
--- local key_of_foo = table.find(tbl, "foo") -- 1
--- local key_of_baz = table.find(tbl, "baz") -- nil
--- ```
--- @generic K, V
--- @param tbl table<K, V> The table to search.
--- @param value V The value to match. Must have an `eq` metamethod set, otherwise will error.
--- @return K? key The first key corresponding to `value`, if any.
function flib_table.find(tbl, value)
  for k, v in pairs(tbl) do
    if v == value then
      return k
    end
  end
end

--- Retrieves the value at the key, or inserts the default value.
--- @generic K, V
--- @param table table<K, V>
--- @param key K
--- @param default_value V
--- @return V
function flib_table.get_or_insert(table, key, default_value)
  local value = table[key]
  if value == nil then
    table[key] = default_value
    return default_value
  end
  return value
end

--- Retrieves the value at the key, or inserts the default value provided by the callback.
--- @generic K, V
--- @param table table<K, V>
--- @param key K
--- @param callback fun(): V
--- @return V
function flib_table.get_or_insert_with(table, key, callback)
  local value = table[key]
  if value == nil then
    value = callback()
    table[key] = value
  end
  return value
end

--- Returns a new table with the keys and values of the source table inverted. Non-unique values are overwritten based
--- on the ordering from `pairs()`.
---
--- ### Examples
---
--- ```lua
--- local tbl = {"foo", "bar", "baz", set = "baz"}
--- local inverted = table.inverted(tbl) -- {foo = 1, bar = 2, baz = "set"}
--- ```
--- @generic K, V
--- @param tbl table<K, V>
--- @return table<V, K>
function flib_table.inverted(tbl)
  local inverted = {}
  for k, v in pairs(tbl) do
    inverted[v] = k
  end
  return inverted
end

--- Transforms the values of the table in-place according to the predicate.
--- @generic K, V, N
--- @param tbl table<K, V>
--- @param predicate fun(value: V, key: V): N?
--- @return table<K, N> # The input table.
function flib_table.map(tbl, predicate)
  for k, v in pairs(tbl) do
    tbl[k] = predicate(v, k)
  end
  return tbl
end

--- Returns a new table with the values transformed according to the predicate.
---
--- ### Examples
---
--- ```lua
--- local tbl = {1, 2, 3, 4, 5}
--- local tbl_times_ten = table.mapped(tbl, function(v) return v * 10 end) -- {10, 20, 30, 40, 50}
--- ```
--- @generic K, V, N
--- @param tbl table<K, V>
--- @param predicate fun(value: V, key: V): N?
--- @return table<K, N>
function flib_table.mapped(tbl, predicate)
  local output = {}
  for k, v in pairs(tbl) do
    output[k] = predicate(v, k)
  end
  return output
end

--- "Reduce" a table's values into a single output value, using the results of a reducer function.
---
--- Calls `reducer(accumulator, value, key)` on each element in the table, returning a single accumulated output value.
---
--- ### Examples
---
--- ```lua
--- local tbl = {10, 20, 30, 40, 50}
--- local sum = table.reduce(tbl, function(acc, v) return acc + v end)
--- local sum_minus_ten = table.reduce(tbl, function(acc, v) return acc + v end, -10)
--- ```
--- @generic K, V, R
--- @param tbl table<K, V>
--- @param reducer fun(acc: R, value: V, key: K): R
--- @param initial_value R? A falsy seed uses the first entry as before. Empty input returns the supplied seed.
--- @return R
function flib_table.reduce(tbl, reducer, initial_value)
  local accumulator = initial_value
  local seeded = not not initial_value
  for key, value in pairs(tbl) do
    if seeded then
      accumulator = reducer(accumulator, value, key)
    else
      accumulator, seeded = value, true
    end
  end
  return accumulator
end

--- Removes all elements from the table for which the predicate returns true.
--- @generic K, V
--- @param tbl table<K, V>
--- @param predicate fun(value: V, key: K): boolean
function flib_table.remove_if(tbl, predicate)
  for k, v in pairs(tbl) do
    if predicate(v, k) then
      tbl[k] = nil
    end
  end
end

--- Shallowly copies the contents of a table into a new table.
--- The parent table will have a new table reference, but any subtables within it will still have the same table reference.
--- Does not copy metatables.
--- @generic T
--- @param tbl T
--- @param use_rawset boolean? Use rawset to set the values (ignores metamethods).
--- @return T The copied table.
function flib_table.shallow_copy(tbl, use_rawset)
  local output = {}
  for k, v in pairs(tbl) do
    if use_rawset then
      rawset(output, k, v)
    else
      output[k] = v
    end
  end
  return output
end

--- Shallowly merge two or more tables.
--- Unlike `table.deep_merge`, this will only combine the top level of the tables.
--- @param tables table[]
--- @return table
function flib_table.shallow_merge(tables)
  local output = {}
  for _, tbl in pairs(tables) do
    for key, value in pairs(tbl) do
      output[key] = value
    end
  end
  return output
end

return flib_table
