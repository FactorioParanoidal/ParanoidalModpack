-- Blank spans split only on first use. Each screen owns its disposable path memo:
-- the two generations bound a long-running view without tracking players on close/load.
local atlas=require "scripts.quantum.atlas"
local M={}
local generation_size=4096
local function path(state,id)
	local name=state.paths[id]
	if not name then
		name=state.previous[id] or atlas.sprite(id)
		if state.used==generation_size then state.previous,state.paths,state.used=state.paths,{},0 end
		state.paths[id]=name;state.used=state.used+1
	end
	return name
end
function M.build(parent)
	local screen=parent.add{type="flow",name="field",direction="vertical",ignored_by_interaction=true,tags={renderer=2}}
	screen.style.vertical_spacing=0;screen.style.width=384;screen.style.height=240
	for _=1,40 do
		local row=screen.add{type="flow",direction="horizontal",ignored_by_interaction=true}
		row.style.horizontal_spacing=0;row.style.height=6
	end
	return screen
end
-- A span's head holds its native widget; its followers hold the numeric head key.
-- Singleton cells need neither a descriptor table nor a second per-row index.
local function remember(cells,k,widget,span)
	cells[k]=widget
	for i=k+1,k+span-1 do cells[i]=k end
end
function M.attach(screen)
	local state={rows=screen.children,cells={},tiles={},paths={},previous={},used=0,dirty={},seen={},splits={}}
	for y,row in ipairs(state.rows) do
		for _,widget in ipairs(row.children) do
			local tags=widget.tags
			remember(state.cells,(y-1)*32+tags.column,widget,tags.span)
		end
	end
	return state
end
local function add(state,row,k,index,span,id)
	local widget=row.add{type="sprite",index=index,sprite=path(state,id),resize_to_sprite=false,
		ignored_by_interaction=true,tags={column=(k-1)%32+1,span=span}}
	widget.style.width=span*12;widget.style.height=6;widget.style.stretch_image_to_widget_size=true
	remember(state.cells,k,widget,span)
	return widget
end
local function single(state,k)
	local cells=state.cells
	local head=type(cells[k])=="number" and cells[k] or k
	local widget=cells[head]
	if cells[head+1]~=head then return widget end
	local last=head+1
	while cells[last+1]==head do last=last+1 end
	local row=state.rows[math.floor((k-1)/32)+1]
	local index=widget.get_index_in_parent()
	local left,right=k-head,last-k
	if left>0 then
		widget.style.width=left*12;widget.tags={column=(head-1)%32+1,span=left}
		index=index+1
		widget=add(state,row,k,index,1,0)
	else
		widget.style.width=12;widget.tags={column=(k-1)%32+1,span=1}
	end
	if right>0 then add(state,row,k+1,index+1,right,0) end
	return widget
end
-- A full redraw can touch all 1280 keys. Keep a dense work list so that a
-- subsequent moving dot need not walk the capacity of that old hash table.
local function differences(dirty,seen,now,old)
	for k,v in pairs(now) do
		if old[k]~=v and not seen[k] then seen[k]=true;dirty[#dirty+1]=k end
	end
	for k in pairs(old) do
		if not now[k] and not seen[k] then seen[k]=true;dirty[#dirty+1]=k end
	end
end
local empty={}
function M.update(state,base,power,motion,mark)
	mark=mark or empty
	if state.base==base and state.power==power and state.motion==motion and state.mark==mark then return end
	local cells=state.cells
	if not state.base then
		for k=1,1280 do state.tiles[k]=motion[k] or power[k] or mark[k] or base[k] or 0 end
		for y,row in ipairs(state.rows) do
			local start=(y-1)*32
			if not cells[start+1] then
				local x=1
				while x<=32 do
					local id=state.tiles[start+x]
					local span=1
					if id==0 then while x+span<=32 and state.tiles[start+x+span]==0 do span=span+1 end end
					add(state,row,start+x,nil,span,id)
					x=x+span
				end
			else
				-- Saved v2 widgets keep the same tags, order and IDs.
				for k=start+1,start+32 do
					local id=state.tiles[k]
					local widget=id~=0 and single(state,k) or (type(cells[k])~="number" and cells[k])
					if widget then
						local name=path(state,id)
						if widget.sprite~=name then widget.sprite=name end
					end
				end
			end
		end
	else
		local dirty,seen,splits=state.dirty,state.seen,state.splits
		if base~=state.base then differences(dirty,seen,base,state.base) end
		if power~=state.power then differences(dirty,seen,power,state.power) end
		if motion~=state.motion then differences(dirty,seen,motion,state.motion) end
		if mark~=state.mark then differences(dirty,seen,mark,state.mark) end
		for i=1,#dirty do
			local k=dirty[i]
			dirty[i],seen[k]=nil,nil
			local id=motion[k] or power[k] or mark[k] or base[k] or 0
			local old=state.tiles[k]
			if old~=id then
				state.tiles[k]=id
				local cell=cells[k]
				if old~=0 or (type(cell)~="number" and cells[k+1]~=k) then cell.sprite=path(state,id)
				else splits[#splits+1]=k end
			end
		end
		-- Widget creation assigns observable GUI indices. Match cold reattachment order.
		if splits[1] then
			table.sort(splits)
			for i=1,#splits do
				local k=splits[i]
				single(state,k).sprite=path(state,state.tiles[k])
				splits[i]=nil
			end
		end
	end
	state.base,state.power,state.motion,state.mark=base,power,motion,mark
end
return M
