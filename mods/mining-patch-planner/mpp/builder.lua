local direction = defines.direction
local mpp_util = require("mpp.mpp_util")
local requests = require("mpp.blueprint_requests")
-- Use the same cell centre as the deconstruction bounds and lane overlays.
local coord_revert_world = mpp_util.revert
local builder = {}

local quality_enabled = script.feature_flags.quality

-- The engine reads the insert plan; build it once per placement batch.
function builder.drill_module_plan(state)
	local size = state.miner.module_inventory_size
	if not size or size == 0 or state.module_choice == "none" then return end
	local item = prototypes.item[state.module_choice]
	if not item or item.type ~= "module" then return end
	local drill = prototypes.entity[state.miner_choice]
	if not drill or drill.type ~= "mining-drill" then return end
	if quality_enabled and state.module_quality_choice and not prototypes.quality[state.module_quality_choice] then return end
	local categories = drill.allowed_module_categories
	if categories and not categories[item.category] then return end
	local slots = {}
	for i = 1, size do slots[i] = {inventory=defines.inventory.mining_drill_modules, stack=i-1} end
	return {{id={name=item.name, quality=state.module_quality_choice}, items={in_inventory=slots}}}
end

---@class GhostSpecification : LuaSurface.create_entity_param.entity_ghost
---@field inner_name? nil
---@field position? nil
---@field grid_x number Grid x coordinate
---@field grid_y number Grid x coordinate
---@field radius number? Object radius or default to 0.5 if nil
---@field extent_w number? Object extent from origin, converted from radius if nil
---@field extent_h number? Object extent from origin, converted from radius if nil
---@field thing GridBuilding Enum for the grid
---@field items BlueprintInsertPlan[]? Requests to set before announcing a ghost
---@field blueprint_requests BlueprintLogisticSections? Private logistic container settings, not insertions
---@field pickup_position MapPosition.0?
---@field drop_position MapPosition.0?

---@class PowerPoleGhostSpecification : GhostSpecification
---@field no_light boolean
---@field ix number
---@field iy number

---@alias EntityBuilderFunction fun(ghost: GhostSpecification, check_allowed: boolean?): LuaEntity?

---@class EntityBuilderOptions
---@field do_deconstruction boolean?

--- Builder for a convenience function that automatically translates
--- internal grid state for a surface.create_entity call
---@param state MinimumPreservedState | State | BeltinatorState
---@param opts EntityBuilderOptions?
---@return EntityBuilderFunction
function builder.create_entity_builder(state, opts)
	opts = opts or {}
	local c = state.coords
	local grid = state.grid
	local DIR = state.direction_choice
	local surface = state.surface
	local gx, gy, tw, th = c.gx, c.gy, c.tw, c.th
	local direction_conv = mpp_util.bp_direction[state.direction_choice]
	local collected_ghosts = state._collected_ghosts
	local request_cache = {} -- shared blueprint rows, local to this placement batch
	-- local is_space = state.is_space

	local deconstruction_planner
	if opts.do_deconstruction then
		deconstruction_planner = storage.script_inventory[state.deconstruction_choice and 2 or 1]
	end
	
	local _player = state.player
	local _force = state.force or _player.force
	local _build_check_type = defines.build_check_type.blueprint_ghost
	local route = state.belt_specification
	local function active()
		return not state.cancelled and not (route and route.retired) and surface.valid
			and _player.valid and _force.valid and _player.force == _force
	end
	return function(spec, check_allowed)
		if not active() then return end
		if not spec.name or not prototypes.entity[spec.name] then return end
		-- A queued layout retains the grid specification across ticks. Do not
		-- replace its prototype name, coordinates or local direction in place.
		local ghost = {}
		for k, value in pairs(spec) do ghost[k] = value end
		-- A synchronous builder (including a sandbox) can revive the ghost from
		-- script_raised_built. The insert plan must already be on the ghost.
		local plan, source = ghost.items, ghost.blueprint_requests
		local rows = requests.prepare(source, request_cache)
		ghost.items, ghost.blueprint_requests = nil, nil
		ghost.raise_built = false -- snapshot the snapped location before notifying even for plain ghosts
		ghost.player = _player
		ghost.force = _force
		---@diagnostic disable-next-line: assign-type-mismatch
		ghost.inner_name = ghost.name
		ghost.name="entity-ghost"
		local position = coord_revert_world(gx, gy, DIR, ghost.grid_x, ghost.grid_y, tw, th)
		---@diagnostic disable-next-line: assign-type-mismatch
		ghost.position = position
		local facing = ghost.direction or direction.north
		ghost.direction = direction_conv[facing] or mpp_util.clamped_rotation(facing, direction_conv[direction.north])
		
		if not quality_enabled then ghost.quality = nil end
		if ghost.quality and not prototypes.quality[ghost.quality] then return end
		
		local pickup, drop = ghost.pickup_position, ghost.drop_position
		if pickup then
			local x, y = mpp_util.rotate((pickup.x or pickup[1]), (pickup.y or pickup[2]), direction[DIR])
			ghost.pickup_position = {x=x, y=y}
		end
		if drop then
			local x, y = mpp_util.rotate((drop.x or drop[1]), (drop.y or drop[2]), direction[DIR])
			ghost.drop_position = {x=x, y=y}
		end

		--local can_place = surface.can_place_entity(ghost)
		if check_allowed and not surface.can_place_entity{
			name = ghost.inner_name,
			-- name = "entity-ghost",
			-- inner_name = ghost.inner_name,
			force = _force,
			position = position,
			direction = ghost.direction,
			build_check_type = _build_check_type,
			--forced = true,
		} then
			return
		end
		
		if deconstruction_planner then
			local x, y = position[1], position[2]
			-- A belt position is the tile centre, not the top-left corner.
			local left_top = {x-.49, y-.49}
			local right_bottom = {x+.49, y+.49}
			surface.deconstruct_area{
				force = _force,
				player = _player,
				area = {
					left_top = left_top,
					right_bottom = right_bottom,
				},
				item = deconstruction_planner,
			}
			-- rendering.draw_rectangle{
			-- 	left_top = left_top,
			-- 	right_bottom = right_bottom,
			-- 	color = {1, 0, 0},
			-- 	surface = surface,
			-- }
		end

		if not active() then return end
		local result = surface.create_entity(ghost)
		if not (result and result.valid and result.type == "entity-ghost") then return end
		local installed_at = result.position
		if (plan or rows) and active() and result.force == _force and result.surface == surface and result.ghost_name == spec.name then
			if plan then result.insert_plan = plan end
			if rows and result.valid then requests.apply(result, source, rows) end
		end
		if result.valid then script.raise_script_built{entity = result} end
		-- A moved ghost no longer represents this grid cell or its undo entry.
		if not (active() and result.valid and result.type == "entity-ghost") then return end
		local p = result.position
		if p.x ~= installed_at.x or p.y ~= installed_at.y then return end
		if result.force == _force and result.surface == surface and result.ghost_name == spec.name then
			if ghost.thing and grid then
				grid:build_specification(spec)
			end
			
			if collected_ghosts then
				collected_ghosts[#collected_ghosts+1] = result
			end
			return result
		end
	end
end

return builder
