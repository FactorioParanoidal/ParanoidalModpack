-- Persistent sparse tiling. Blank spans split only on first use; existing cells never
-- move between slots. At most 1280 widgets, no per-frame pool repacking or width churn.
local atlas=require "scripts.quantum.atlas"
local M={}
local paths={}
local function path(id)
	local name=paths[id]
	if not name then name=atlas.sprite(id);paths[id]=name end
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
function M.attach(screen)
	local state={rows={},cells={},tiles={}}
	for y,gui in ipairs(screen.children) do
		local row={gui=gui,entries={}}
		state.rows[y]=row
		for _,widget in ipairs(gui.children) do
			local tags=widget.tags
			local entry={widget=widget,column=tags.column,span=tags.span}
			row.entries[#row.entries+1]=entry
			for x=entry.column,entry.column+entry.span-1 do state.cells[(y-1)*32+x]=entry end
		end
	end
	return state
end
local function add(state,row,y,index,column,span,id)
	local widget=row.gui.add{type="sprite",index=index,sprite=path(id),resize_to_sprite=false,
		ignored_by_interaction=true,tags={column=column,span=span}}
	widget.style.width=span*12;widget.style.height=6;widget.style.stretch_image_to_widget_size=true
	local entry={widget=widget,column=column,span=span}
	table.insert(row.entries,index,entry)
	for x=column,column+span-1 do state.cells[(y-1)*32+x]=entry end
	return entry
end
local function single(state,k)
	local entry=state.cells[k]
	if entry.span==1 then return entry.widget end
	local y=math.floor((k-1)/32)+1
	local column=(k-1)%32+1
	local row=state.rows[y]
	local index
	for i,v in ipairs(row.entries) do if v==entry then index=i;break end end
	local left=column-entry.column
	local right=entry.span-left-1
	if left>0 then
		entry.span=left
		entry.widget.style.width=left*12;entry.widget.tags={column=entry.column,span=left}
		entry=add(state,row,y,index+1,column,1,0)
		index=index+1
	else
		entry.span=1
		entry.widget.style.width=12;entry.widget.tags={column=column,span=1}
	end
	if right>0 then add(state,row,y,index+1,column+1,right,0) end
	return entry.widget
end
local function differences(dirty,now,old)
	for k,v in pairs(now) do if old[k]~=v then dirty[k]=true end end
	for k in pairs(old) do if not now[k] then dirty[k]=true end end
end
local empty={}
function M.update(state,base,power,motion,mark)
	mark=mark or empty
	if state.base==base and state.power==power and state.motion==motion and state.mark==mark then return end
	if not state.base then
		for k=1,1280 do state.tiles[k]=motion[k] or power[k] or mark[k] or base[k] or 0 end
		for y,row in ipairs(state.rows) do
			if #row.entries==0 then
				local x=1
				while x<=32 do
					local id=state.tiles[(y-1)*32+x]
					local span=1
					if id==0 then while x+span<=32 and state.tiles[(y-1)*32+x+span]==0 do span=span+1 end end
					add(state,row,y,#row.entries+1,x,span,id)
					x=x+span
				end
			else
				-- Saved widgets have no local cache: initialize every occupied cell and blank.
				for x=1,32 do
					local k=(y-1)*32+x
					local id=state.tiles[k]
					local widget=id~=0 and single(state,k) or (state.cells[k].column==x and state.cells[k].widget)
					if widget and widget.sprite~=path(id) then widget.sprite=path(id) end
				end
			end
		end
	else
		local dirty={}
		if base~=state.base then differences(dirty,base,state.base) end
		if power~=state.power then differences(dirty,power,state.power) end
		if motion~=state.motion then differences(dirty,motion,state.motion) end
		if mark~=state.mark then differences(dirty,mark,state.mark) end
		local splits
		for k in pairs(dirty) do
			local id=motion[k] or power[k] or mark[k] or base[k] or 0
			if state.tiles[k]~=id then
				state.tiles[k]=id
				local entry=state.cells[k]
				if entry.span==1 then entry.widget.sprite=path(id)
				else
					splits=splits or {}; splits[#splits+1]=k
				end
			end
		end
		-- Widget creation assigns observable GUI indices. A warm update must
		-- split blanks in the same order as cold reattachment, even above key 1024.
		if splits then
			table.sort(splits)
			for _,k in ipairs(splits) do single(state,k).sprite=path(state.tiles[k]) end
		end
	end
	state.base,state.power,state.motion,state.mark=base,power,motion,mark
end
return M
