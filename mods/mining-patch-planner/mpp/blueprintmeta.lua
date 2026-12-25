local NORTH = defines.direction.north

---@class EvaluatedBlueprint
---@field valid boolean Are all blueprint entities valid
---@field w number
---@field h number
---@field tw number Runtime transposed width
---@field th number Runtime transposed height
---@field ox number Start offset x
---@field oy number Start offset y
---@field entities BlueprintEntityEx[] All entities in the blueprint
---@field entity_names table<string, number>
---@field miner_name string Mining drill name
local bp_meta = {}
bp_meta.__index = bp_meta

---@class BlueprintEntityEx : BlueprintEntity
---@field capstone_x boolean
---@field capstone_y boolean
---@field pickup_position Vector.0
---@field drop_position Vector.0

---Blueprint analysis data
---@param bp LuaItemStack
---@return EvaluatedBlueprint
function bp_meta:new(bp)
	---@type EvaluatedBlueprint
	local new = setmetatable({}, self)

	local grid = bp.blueprint_snap_to_grid
	new.w, new.h = grid and grid.x or 0, grid and grid.y or 0
	new.ox, new.oy = 0, 0
	if bp.blueprint_position_relative_to_grid then
		new.ox = bp.blueprint_position_relative_to_grid.x
		new.oy = bp.blueprint_position_relative_to_grid.y
	end
	new.entities = bp.get_blueprint_entities() or {}
	new.entity_names = bp.cost_to_build

	new:check_valid()

	return new
end

---Marks capstone BlueprintEntities
function bp_meta:evaluate_tiling()
	local sw, sh = self.w, self.h
	-- The trailing edge closes the final repetition. Blueprint serialization
	-- order does not tell us which of two seam entries is the trailing one.
	local rows = {}
	for _, ent in ipairs(self.entities) do
		local x, y = ent.position.x, ent.position.y
		ent.direction = ent.direction or NORTH
		local row = rows[y] or {}
		row[x], rows[y] = true, row
	end
	for _, ent in ipairs(self.entities) do
		local x, y = ent.position.x, ent.position.y
		ent.capstone_x = rows[y][x-sw]
		ent.capstone_y = rows[y-sh] and rows[y-sh][x]
	end
end

function bp_meta:evaluate_miners()
	self.miner_name, self.miner_quality = nil, nil
	local reach
	for _, ent in ipairs(self.entities) do
		local proto = prototypes.entity[ent.name]
		if not proto or (ent.quality and not prototypes.quality[ent.quality]) then return false end
		if proto.type == "mining-drill" then
			if self.miner_name and self.miner_name ~= ent.name then return false end
			self.miner_name = ent.name
			-- The convolution has one radius. Use the smallest for mixed
			-- qualities but retain the individual quality on each ghost.
			local quality = ent.quality or "normal"
			local radius = proto.get_mining_drill_radius(quality)
			if not radius or not proto.vector_to_place_result then return false end
			if not reach or radius < reach then reach, self.miner_quality = radius, quality end
		end
	end
	return self.miner_name ~= nil
end

---@return BlueprintEntityEx[]
function bp_meta:get_mining_drills()
	local miner_name = self.miner_name
	local mining_drills = {}
	for _, ent in pairs(self.entities) do
		if ent.name == miner_name then
			mining_drills[#mining_drills+1] = ent
		end
	end
	return mining_drills
end

function bp_meta:check_valid()
	self.valid = false
	if not (self.w and self.h and self.w > 0 and self.h > 0 and self.entities and self:evaluate_miners()) then return false end
	for k, v in pairs(self.entity_names or {}) do
		local name = type(v) == "table" and v.name or k
		if not prototypes.item[name] then return false end
		if type(v) == "table" and v.quality and not prototypes.quality[v.quality] then return false end
	end
	if self.tiling_version ~= 2 then
		self:evaluate_tiling()
		self.tiling_version = 2
	end
	self.valid = true
	return true
end

---Returns resource categories for a blueprint
---@return table<string, boolean>
function bp_meta:get_resource_categories()
	local categories = {}
	local proto = prototypes.entity[self.miner_name]
	if proto and proto.resource_categories then
		for cat, bool in pairs(proto.resource_categories) do
			categories[cat] = bool
		end
	end
	return categories
end

---@return table<string, GridBuilding>
function bp_meta:get_entity_categories()
	---@type table<string, GridBuilding>
	local categories = {
		["mining-drill"] = "miner",
		["beacon"] = "beacon",
		["transport-belt"] = "belt",
		["underground-belt"] = "belt",
		["splitter"] = "belt",
		["inserter"] = "inserter",
		["container"] = "container",
		["logistic-container"] = "container",
		["linked-container"] = "container",
		["pipe"] = "pipe",
		["pipe-to-ground"] = "pipe",
		["loader"] = "inserter",
		["loader-1x1"] = "inserter",
		["electric-pole"] = "pole",
		["assembling-machine"] = "assembler",
	}

	---@type table<string, GridBuilding>
	local category_map = {}

	for _, ent in pairs(self.entities) do
		local name = ent.name
		local category = category_map[name]
		if not category then
			local ent_type = prototypes.entity[name].type
			category = categories[ent_type] or "other"
			category_map[name] = category
		end
	end

	return category_map
end

return bp_meta
