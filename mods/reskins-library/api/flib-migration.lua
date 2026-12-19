-- Paranoidal: flib 0.17 removed the deprecated flib_migration module. This is its code from flib 0.16.5
-- (MIT License, Copyright (c) 2020 raiguard, see the LICENSE of the flib mod).
-- Preserve the formatting API; compare numeric components and run steps in release order.

local flib_migration = {}

local string = string
local table = table

local version_pattern = "%d+"
local version_format = "%02d"

--- Format components for display. A minimum field width does not imply numeric ordering.
--- @param version string
--- @param format string? default: `%02d`
--- @return string?
function flib_migration.format_version(version, format)
  if version then
    format = format or version_format
    local tbl = {}
    for v in string.gmatch(version, version_pattern) do
      tbl[#tbl + 1] = string.format(format, v)
    end
    if next(tbl) then
      return table.concat(tbl, ".")
    end
  end
  return nil
end

--- Return -1, 0, 1 or nil for an invalid version. Preserve legacy custom sort
--- formats but never use a decimal minimum width as a numeric upper bound.
function flib_migration.compare_versions(left, right, format)
  if not left or not right then return nil end
  if format and not format:match("^%%0?%d*d$") then
    local a = flib_migration.format_version(left, format)
    local b = flib_migration.format_version(right, format)
    if not a or not b then return nil end
    return a == b and 0 or (a < b and -1 or 1)
  end

  local next_left = string.gmatch(left, version_pattern)
  local next_right = string.gmatch(right, version_pattern)
  local a, b = next_left(), next_right()
  if not a or not b then return nil end
  while a and b do
    local x, y = tonumber(a), tonumber(b)
    if x ~= y then return x < y and -1 or 1 end
    a, b = next_left(), next_right()
  end
  if a then return 1 end
  if b then return -1 end
  return 0
end

--- Check if current_version is newer than old_version.
--- @param old_version string
--- @param current_version string
--- @param format string? default: `%02d`
--- @return boolean?
function flib_migration.is_newer_version(old_version, current_version, format)
  local order = flib_migration.compare_versions(old_version, current_version, format)
  return order and order < 0
end

--- Run migrations against the given version.
--- @param old_version string
--- @param migrations table<string, fun(...: any)>
--- @param format? string default: `%02d`
--- @param ... any All additional arguments will be passed to each function within `migrations`.
function flib_migration.run(old_version, migrations, format, ...)
  local pending = {}
  for version in pairs(migrations) do
    if flib_migration.is_newer_version(old_version, version, format) then
      pending[#pending + 1] = version
    end
  end
  table.sort(pending, function(a, b)
    local order = flib_migration.compare_versions(a, b, format)
    if order == 0 then return a < b end
    return order < 0
  end)
  for _, version in ipairs(pending) do migrations[version](...) end
end

--- Determine if migrations need to be run for this mod, then run them if needed.
--- @param e ConfigurationChangedData
--- @param migrations? table<string, fun(...: any)>
--- @param mod_name? string The mod to check against. Defaults to the current mod.
--- @param ... any All additional arguments will be passed to each function within `migrations`.
--- @return boolean run_generic_micrations
function flib_migration.on_config_changed(e, migrations, mod_name, ...)
  local changes = e.mod_changes[mod_name or script.mod_name]
  local old_version = changes and changes.old_version
  if old_version then
    if migrations then
      flib_migration.run(old_version, migrations, nil, ...)
    end
    return true
  end
  return false
end

--- Handle on_configuration_changed with the given generic and version-specific migrations. Will override any existing
--- on_configuration_changed event handler. Both arguments are optional.
--- @param version_migrations table<string, fun(...: any)>?
--- @param generic_handler fun(e: ConfigurationChangedData)?
function flib_migration.handle_on_configuration_changed(version_migrations, generic_handler)
  script.on_configuration_changed(function(e)
    if flib_migration.on_config_changed(e, version_migrations) and generic_handler then
      generic_handler(e)
    end
  end)
end

return flib_migration
