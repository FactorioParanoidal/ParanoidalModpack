-- One inert camera target, not a surface per player or per machine. Projection
-- objects, clocks and the decision to touch the world are per saved open view.
local mesh=require 'scripts.quantum.vector.mesh'
local number=require 'scripts.quantum.vector.number'
local M={}
local centre={16,16}
local brush=mesh.new()

local function surface()
	local s=storage.pds_optical_surface
	if s and s.valid then return s end
	local name='pds-quantum-optics'
	local suffix=0
	while game.get_surface(name) do
		suffix=suffix+1
		name='pds-quantum-optics-'..suffix
	end
	s=game.create_surface(name,{
		width=64,height=64,peaceful_mode=true,no_enemies_mode=true,
		default_enable_all_autoplace_controls=false,autoplace_controls={},
		autoplace_settings={
			entity={treat_missing_as_default=false,settings={}},
			decorative={treat_missing_as_default=false,settings={}},
			tile={treat_missing_as_default=false,settings={}},
		},
	})
	storage.pds_optical_surface=s
	s.generate_with_lab_tiles=true
	s.show_clouds=false
	s.always_day=true
	s.freeze_daytime=true
	for _,force in pairs(game.forces) do force.set_surface_hidden(s,true) end
	s.request_to_generate_chunks(centre,0)
	return s
end

function M.force_created(event)
	local s=storage.pds_optical_surface
	if s and s.valid then event.force.set_surface_hidden(s,true) end
end

function M.surface_cleared(event)
	local s=storage.pds_optical_surface
	if s and s.valid and s.index==event.surface_index then s.request_to_generate_chunks(centre,0) end
end

function M.attach(player,canvas)
	local s=surface()
	local zoom=player.display_scale/player.display_density_scale
	local camera=canvas.lens
	if not camera then
		canvas.clear()
		camera=canvas.add{type='camera',name='lens',position=centre,surface_index=s.index,
			zoom=zoom,ignored_by_interaction=true}
		camera.style.size={384,240}
	elseif camera.surface_index~=s.index then
		camera.surface_index=s.index
		camera.position=centre
		camera.zoom=zoom
	end
	return {camera=camera,surface=s}
end

function M.release(track)
	local state=track and track.vector
	if not state then return end
	for _,slot in ipairs(state.pool) do
		if slot.object.valid then slot.object.destroy() end
	end
	track.vector=nil
	-- Don't retain the largest strip arena after the last camera closes.
	for _,other in pairs(storage.pds_quantum_tracks or {}) do
		if other.vector then return end
	end
	brush=mesh.new()
end

-- Rendering copies the vertices. Only the handles, not the vertex buffers or
-- the pure mode caches, belong to the save. Slot order is also painter order.
local function submit(state,start)
	local count=start
	for _,b in ipairs(brush:finish()) do
		count=count+1
		local slot=state.pool[count]
		if not slot then
			local obj=rendering.draw_polygon{surface=state.surface,players={state.player},target=centre,
				color=mesh.color(b.ink),vertices=b.v}
			state.pool[count]={object=obj,ink=b.ink}
		else
			local obj=slot.object
			obj.vertices=b.v
			if slot.ink~=b.ink then obj.color=mesh.color(b.ink); slot.ink=b.ink end
			if count>state.visible then obj.visible=true end
		end
	end
	return count
end

local function prepare(view,mode,sample)
	local q=view.numeric
	if not q or q.id~=mode.id or q.value~=sample.amount or q.input_low~=sample.low then
		local old=q
		q=number.read(sample.amount,sample.low)
		q.id,q.value,q.input_low=mode.id,sample.amount,sample.low
		if mode.prepare then
			if old and old.id==mode.id and old.n==q.n then q.figure=old.figure
			else
				q.figure={n=q.n}
				mode.prepare(q.figure)
			end
		end
		view.numeric=q
	end
	return q
end

function M.draw(player,view,track,mode,sample,frame)
	local screen=view.screen
	if not screen.surface.valid or not screen.camera.valid then
		screen=M.attach(player,view.body.pds_quantum_cycle)
		view.screen=screen
	end
	local state=track.vector
	-- A configuration change can clear rendering without closing the GUI.
	if state and (state.surface~=screen.surface or not state.pool[1] or not state.pool[1].object.valid) then
		M.release(track); state=nil
	end
	local q=prepare(view,mode,sample)
	local pending=not not sample.pending
	if not mode.live or pending then frame=nil end
	if state and state.id==mode.id and state.value==sample.amount and state.low==sample.low
		and state.pending==pending and state.frame==frame then return q end
	if not state then
		state={pool={},visible=0,surface=screen.surface,player=player.index}
		track.vector=state
	end
	if state.id~=mode.id or state.pending~=pending then
		brush:reset()
		brush:rect(mode.bg or 0x070d18,-724,-453,1448,906)
		brush.z=1
		if not pending and mode.backdrop then mode.backdrop(brush) end
		state.fixed=submit(state,0)
		state.prefix=nil
	end
	-- The integer figure and the fractional rail have independent invalidation.
	-- In particular, changing tank fractions do not reconstruct an entire city.
	local figure = q.figure or q
	local rebuild = not state.prefix or state.integer ~= q.n
	if rebuild then
		state.prefix=state.fixed
		if not pending and mode.structure then
			brush:reset()
			mode.structure(brush,figure)
			state.prefix=submit(state,state.fixed)
		end
	end
	local old_end = state.figure_end
	if rebuild or not old_end or state.frame ~= frame then
		brush:reset()
		if pending then
			for i=-1,1 do brush:diamond(0x677e91,i*32,0,9,9) end
		else mode.paint(brush,figure,frame and frame/60 or nil) end
		state.figure_end=submit(state,state.prefix)
	end
	local count = state.figure_end
	if not pending and (q.high or q.shift~=0 or q.frac~=0 or q.low) then
		if not rebuild and old_end==count and state.value==sample.amount and state.low==sample.low then
			count=state.visible
		else
			brush:reset()
			number.loupe(brush,q)
			count=submit(state,count)
		end
	end
	state.integer=q.n
	-- Reuse a mode's high-water mark, not a previous mode's entire pool.
	if state.id~=mode.id then
		for i=#state.pool,count+1,-1 do state.pool[i].object.destroy(); state.pool[i]=nil end
	else
		for i=count+1,state.visible do state.pool[i].object.visible=false end
	end
	state.id,state.value,state.low=mode.id,sample.amount,sample.low
	state.pending,state.frame,state.visible=pending,frame,count
	return q
end

return M
