-- The selector never owns a stock sample. Native drop-down entries retain their
-- LocalisedStrings, so the same saved index works for players in either language.
local modes=require 'scripts.quantum.modes'
local shared=require 'scripts.shared'
local L='pds-quantum.'
local M={select_name='pds_quantum_select',pause_name='pds_quantum_pause'}
local choices={}
for i,mode in ipairs(modes.list) do
	choices[i]={'',string.format('%02d  ',i),{L..mode.id}}
end

function M.build(body,index)
	local bar=body.add{type='flow',name='pds_mode_bar',direction='horizontal'}
	bar.style.horizontal_spacing,bar.style.vertical_align=6,'center'
	bar.add{type='drop-down',name=M.select_name,items=choices,selected_index=index,
		tooltip={L..'select-tip'}}.style.width=282
	bar.add{type='button',name=M.pause_name,visible=false,mouse_button_filter={'left'},
		tooltip={L..'pause-tip'}}.style.size={96,28}
	local family=bar.add{type='label',name='pds_family'}
	family.style.width,family.style.font,family.style.horizontal_align=96,'default-small','center'
end

function M.update(body,mode,paused,labels,changed)
	if not changed and (not mode.live or labels.paused==paused) then return end
	local bar=body.pds_mode_bar
	if changed then
		bar[M.select_name].selected_index=modes.by_id[mode.id]
		bar[M.pause_name].visible=not not mode.live
		bar.pds_family.visible=not mode.live
		bar.pds_family.caption={L..(mode.vector and 'numeric' or 'classic')}
	end
	if mode.live then
		local button=bar[M.pause_name]
		button.caption={L..(paused and 'resume' or 'pause')}
		button.toggled=not not paused
		labels.paused=paused
	end
end

function M.readout(label,mode,sample,desc,key)
	if key.number==desc and key.pending==sample.pending and key.fluid==sample.fluid then return end
	local caption,tip
	if sample.pending then caption,tip={L..'pending'},{L..'pending-tip'}
	else
		local text=sample.fluid and shared.format_reading(sample.amount) or shared.format_item_total(sample.amount,sample.low)
		caption={L..(sample.fluid and 'stock-fluid' or 'stock-items'),text}
		if desc.high then
			local high={L..'high',shared.format_exact(desc.n)}
			if sample.fluid then caption=high end
			tip={'',high,'\n',{L..'high-tip'}}
		elseif desc.shift~=0 then
			tip={'',{L..'shift',shared.format_exact(desc.n),desc.shift},'\n',{L..'shift-tip'}}
		else tip={L..(desc.frac>0 and 'fraction-tip' or mode.live and 'live-tip' or 'numeric-tip')} end
		if desc.low then tip={'',tip,'\n',{L..'tail-tip',shared.format_reading(desc.low)}} end
	end
	label.caption,label.tooltip=caption,tip
	key.number,key.pending,key.fluid=desc,sample.pending,sample.fluid
end

return M
