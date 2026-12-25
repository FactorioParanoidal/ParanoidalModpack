-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md.

---@class Reskins.Control
local control = {}

function control.on_init()
	-- Only messages already sent belong here. Installation is checked live.
	storage.notify = {}
end

function control.update_notifications(changes)
	local notify = storage.notify or {}
	storage.notify = notify
	for suite, value in pairs(notify) do
		if type(value) == "table" then
			-- A legacy true also meant 'installed at init'. Preserve it as a
			-- previous notification only for a suite already missing before this change.
			local name = "reskins-" .. suite
			local change = changes[name]
			local previously_installed = script.active_mods[name] or (change and change.old_version)
			notify[suite] = value.status and not previously_installed or nil
		end
	end
end

return control
