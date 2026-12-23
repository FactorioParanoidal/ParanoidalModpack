-- The reactor prototype still owns the cell, its quality, the ash and the heat
-- connections. Keep it running. Meter the last native tick, not an on/off PWM.
local T={}
local min,max=math.min,math.max

function T.block(b)
  local e=b.entity
  if e.disabled_by_control_behavior or e.status==defines.entity_status.disabled_by_control_behavior
      or (e.disabled_by_script and not b.paused) then return 'external' end
  local burner=e.burner;local stack=burner.currently_burning
  local burning=stack and burner.remaining_burning_fuel>0
  if not burning and burner.inventory.is_empty() then return 'fuel' end
  local spent=burner.burnt_result_inventory
  if e.status==defines.entity_status.full_burnt_result_output or spent and spent.is_full() then return 'spent' end
  if spent and not spent.is_empty() then
    local cell,q
    if burning then cell,q=stack.name,stack.quality
    else
      local inv=burner.inventory
      for i=1,#inv do
        local nextCell=inv[i]
        if nextCell.valid_for_read then cell,q=nextCell.prototype,nextCell.quality;break end
      end
    end
    if cell and cell.burnt_result and not spent.can_insert{name=cell.burnt_result.name,quality=q or 'normal',count=1} then return 'spent' end
  end
end

local function anchor(b,burner,tick)
  local x=burner.currently_burning
  b.fuel=x and x.name.name;b.quality=x and x.quality and x.quality.name
  b.left=burner.remaining_burning_fuel;b.last_tick=tick
  b.bonus=b.entity.neighbour_bonus;b.sampleTemp=b.entity.temperature
end

-- Only an actual interlock, a stop or a zero-load core closes the gate. Never
-- clear another script's stop. Save the settings that pay for the NEXT tick.
function T.drive(b,duty,gain,saving)
  local e=b.entity;local root=storage.pnuc_zones;local id=e.unit_number
  if duty<=0 then
    if not e.disabled_by_script then e.disabled_by_script=true;b.paused=true end
    if root.burning then root.burning[id]=nil end
    b.draw=nil;b.last_tick=nil;b.atLimit=nil
    return
  end
  if b.paused then e.disabled_by_script=false;b.paused=nil end
  root.burning=root.burning or {};root.burning[id]=b
  if not b.draw then anchor(b,e.burner,game.tick) end
  b.draw=duty;b.gain=gain or 0;b.discount=saving or 0
end

local function settle(b,tick)
  local e=b.entity;local burner=e.burner;local x=burner.currently_burning
  local left=burner.remaining_burning_fuel;local bonus=e.neighbour_bonus
  local buffer=e.prototype.heat_buffer_prototype
  local ceiling,capacity=buffer.max_temperature,buffer.specific_heat
  local temp=e.temperature
  b.atLimit=nil
  if x and b.fuel==x.name.name and b.quality==(x.quality and x.quality.name) and b.last_tick==tick-1 then
    local native=b.left-left
    local limit=b.nominal*1e6/60
    -- An ambiguous boundary (first cell, turnover, quality change, external
    -- edit) can never give a refund or generate fusion heat. No energy debt.
    if native>0 and native<=limit+1 then
      local paid=native*b.draw*(1-b.discount)
      if paid<native then burner.remaining_burning_fuel=left+(native-paid) end
      local base=native*(1+min(b.bonus,bonus))
      local made=base*b.draw*(1+b.gain)
      -- A native tick may have already clipped. With no neighbours only the
      -- observed rise could enter the vessel. On a network, subtract the full
      -- unpaid part even at saturation: a sink may have taken it this tick.
      -- This reserves at most one tick of headroom, never a future heat credit.
      if temp>=ceiling then
        b.atLimit=true
        if made<base and not next(e.heat_neighbours) then
          base=min(base,max(0,temp-b.sampleTemp)*capacity)
        end
      end
      if made~=base then
        temp=max(buffer.default_temperature,min(ceiling,temp+(made-base)/capacity))
        e.temperature=temp
      end
      b.paidJ=(b.paidJ or 0)+paid;b.madeJ=(b.madeJ or 0)+made
    end
  end
  b.fuel=x and x.name.name;b.quality=x and x.quality and x.quality.name
  b.left=burner.remaining_burning_fuel;b.last_tick=tick;b.bonus=bonus;b.sampleTemp=temp
end

function T.advance(root,tick)
  if not root.burning then return end
  for id,b in pairs(root.burning) do
    if not b.entity.valid then root.burning[id]=nil else settle(b,tick) end
  end
end

-- Rolling two-second gross generation and fuel meters. The derivative, unlike
-- the gross reading, also includes heat removed by the network and clipping.
function T.meter(b,tick,period)
  local h=b.history or {};b.history=h
  local i=(h.index or 0)%(120/period)+1;h.index=i
  local row=h[i] or {0,0};h[i]=row
  local temp=b.entity.temperature
  b.rise=row[4]==tick-120 and (temp-row[3])/2 or nil
  local paid,made=b.paidJ or 0,b.madeJ or 0
  h.sum=max(0,(h.sum or 0)-row[1]+paid);h.net=max(0,(h.net or 0)-row[2]+made)
  row[1],row[2],row[3],row[4]=paid,made,temp,tick
  b.paidJ,b.madeJ=0,0;b.fuelMW=h.sum/2e6;b.heat=h.net/2e6
end
return T
