-- State owned only between arriving at a provider/refueler and leaving it. A split can invalidate the LuaTrain
-- before on_train_created, but the surviving wagon entities (including the other half of the split) stay valid.
local cleanup = {}

function cleanup.track_wagon(train, wagon)
	local list = train.wagon_restore or {}
	train.wagon_restore = list
	local saved = { entity = wagon, filters = {}, applied = {}, n = 0 }
	list[#list + 1] = saved
	return saved
end

-- Both values originate from get_filter, not the table passed to set_filter.
local function same_filter(a, b)
	if not a or not b then return false end
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	return a.name == b.name and a.quality == b.quality and a.comparator == b.comparator
end

function cleanup.restore_wagons(train)
	local list = train.wagon_restore
	if list then
		train.wagon_restore = nil
		for _, saved in ipairs(list) do
			local wagon = saved.entity
			local inv = wagon.valid and wagon.get_inventory(defines.inventory.cargo_wagon)
			if inv then
				local size = #inv
				local overlays = inv.supports_filters() and saved.applied
				for i, overlay in pairs(overlays or {}) do
					if i <= size and same_filter(inv.get_filter(i), overlay) then
						local f = saved.filters[i]
						-- A removed prototype or quality cannot be restored after a configuration change.
						if type(f) == "string" then
							if not prototypes.item[f] then f = nil end
						elseif f and ((f.name and not prototypes.item[f.name]) or (f.quality and not prototypes.quality[f.quality])) then
							f = nil
						end
						inv.set_filter(i, f)
					end
				end
				if saved.bar and saved.applied_bar and inv.supports_bar() and inv.get_bar() == saved.applied_bar then
					inv.set_bar(math.min(saved.bar, size + 1))
				end
			end
		end
	-- A boolean or pre-overlay snapshot cannot identify any currently owned filter.
	end
	train.has_filtered_wagon = nil
end

-- These are script snapshots, so unlike filters still in the inventory the engine does not rename their ids.
local function migrate_set(filters, migrations)
		for slot, f in pairs(filters or {}) do
			if type(f) == "string" then
				local name = migrations.item[f]
				if name == "" then filters[slot] = nil elseif name then filters[slot] = name end
			else
				local name = migrations.item[f.name]
				local quality = f.quality and migrations.quality[f.quality]
				if name == "" or quality == "" then filters[slot] = nil
				else f.name, f.quality = name or f.name, quality or f.quality end
			end
		end
end

function cleanup.migrate_filters(list, migrations)
	for _, saved in ipairs(list) do
		migrate_set(saved.filters, migrations)
		migrate_set(saved.applied, migrations)
	end
end

function cleanup.release_refueler(map_data, train)
	local id = train.refueler_id
	if not id then return end
	train.refueler_id = nil
	local refueler = map_data.refuelers[id]
	if not refueler then return end
	refueler.trains_total = math.max(0, refueler.trains_total - 1)
	-- A train merely en route must not clear the outputs of a different train already parked there.
	if train.status == STATUS_F then
		unset_wagon_combs(map_data, refueler)
		if refueler.entity_comb.valid then set_combinator_output(map_data, refueler.entity_comb, nil) end
	end
end

return cleanup
