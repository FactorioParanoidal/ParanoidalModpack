-- Derived from flib_migration in flib 0.16.5 (MIT, Copyright (c) 2020 raiguard).
-- Retain the old helper interface without depending on the removed flib module.
local migration = {}

local function numbers(version)
	if not version then return end
	local parts = {}
	for part in string.gmatch(version, "%d+") do parts[#parts + 1] = tonumber(part) end
	if #parts > 0 then return parts end
end

function migration.format_version(version, format)
	local parts = numbers(version)
	if not parts then return nil end
	for i, number in ipairs(parts) do parts[i] = string.format(format or "%02d", number) end
	return table.concat(parts, ".")
end

-- A two-digit minimum width does not make e.g. 2.100 sort after 2.99.
-- Honor a caller-provided custom comparison format as in the vendored API.
function migration.compare(a, b, format)
	if format then
		local x, y = migration.format_version(a, format), migration.format_version(b, format)
		if not x or not y then return nil end
		return x == y and 0 or (x < y and -1 or 1)
	end
	local x, y = numbers(a), numbers(b)
	if not x or not y then return nil end
	for i = 1, math.max(#x, #y) do
		local left, right = x[i] or 0, y[i] or 0
		if left ~= right then return left < right and -1 or 1 end
	end
	return 0
end

function migration.is_newer_version(old_version, current_version, format)
	local result = migration.compare(current_version, old_version, format)
	if result ~= nil then return result > 0 end
	return nil
end

function migration.run(old_version, migrations, format, ...)
	local pending = {}
	for version in pairs(migrations) do
		if migration.is_newer_version(old_version, version, format) then pending[#pending + 1] = version end
	end
	table.sort(pending, function(a, b)
		local result = migration.compare(a, b, format)
		if result == 0 then return a < b end
		return result < 0
	end)
	for _, version in ipairs(pending) do migrations[version](...) end
end

function migration.on_config_changed(event, migrations, mod_name, ...)
	local change = event.mod_changes and event.mod_changes[mod_name or script.mod_name]
	if not (change and change.old_version) then return false end
	if migrations then migration.run(change.old_version, migrations, nil, ...) end
	return true
end

function migration.handle_on_configuration_changed(version_migrations, generic_handler)
	script.on_configuration_changed(function(event)
		if migration.on_config_changed(event, version_migrations) and generic_handler then generic_handler(event) end
	end)
end

return migration
