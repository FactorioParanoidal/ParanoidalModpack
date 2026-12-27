-- Shared geometry for sections, drill trials and background readings. All boxes
-- are half-open in centre coordinates; collision boxes can cross chunk borders.
local M={}
local floor,ceil,min,max=math.floor,math.ceil,math.min,math.max
function M.key(x,y) return x..":"..y end
function M.box(a,b)
  local x1,y1,x2,y2=floor(a.x),floor(a.y),floor(b.x),floor(b.y)
  return {x1=min(x1,x2),y1=min(y1,y2),x2=max(x1,x2)+1,y2=max(y1,y2)+1}
end
function M.contains(a,p)
  return p.x>=a.x1 and p.x<a.x2 and p.y>=a.y1 and p.y<a.y2
end
function M.parts(a,limit)
  local x1,y1=floor(a.x1/32),floor(a.y1/32)
  local x2,y2=ceil(a.x2/32)-1,ceil(a.y2/32)-1
  if x2<x1 or y2<y1 or (x2-x1+1)*(y2-y1+1)>limit then return end
  local out={}
  for x=x1,x2 do for y=y1,y2 do
    out[#out+1]={x=x,y=y,x1=max(x*32,a.x1),y1=max(y*32,a.y1),x2=min(x*32+32,a.x2),y2=min(y*32+32,a.y2)}
  end end
  return out
end
function M.visible(surface,force,part)
  local chunk={part.x,part.y}
  return surface.is_chunk_generated(chunk) and force.is_chunk_visible(surface,chunk)
end
function M.bounds(a) return {{a.x1,a.y1},{a.x2,a.y2}} end
function M.finite(si,name)
  local p=prototypes.entity[name]
  if not p or p.type~="resource" or p.infinite_resource then return false end
  local cfg=storage.surfaces[si].config[name]
  if cfg and cfg.type=="resource-liquid" then return false end
  for _,prod in ipairs(p.mineable_properties.products or {}) do if prod.type=="fluid" then return false end end
  return true
end
local function read_box(surface,box,out)
  local rows=surface.find_entities_filtered{type="resource",area=M.bounds(box),limit=1025}
  if #rows>=1025 then return false end
  for _,entity in ipairs(rows) do
    local p=entity.position
    if M.contains(box,p) and entity.amount>0 then
      out[#out+1]={x=p.x,y=p.y,name=entity.name,amount=entity.amount}
    end
  end
  return true
end
function M.read(surface,force,part,split)
  if not M.visible(surface,force,part) then return nil,"fog" end
  local rows={}
  if not split then
    if not read_box(surface,part,rows) then return nil,"dense" end
  else
    -- One bounded refinement on a later pass, never retry recursively.
    local x,y=(part.x1+part.x2)/2,(part.y1+part.y2)/2
    for _,xs in ipairs({{part.x1,x},{x,part.x2}}) do
      for _,ys in ipairs({{part.y1,y},{y,part.y2}}) do
        if not read_box(surface,{x1=xs[1],x2=xs[2],y1=ys[1],y2=ys[2]},rows) then return nil,"dense" end
      end
    end
  end
  return rows
end
function M.owners(surface,info,rows)
  if #rows==0 then return true end
  local ci,cj=info.prefix.."ci",info.prefix.."cj"
  local positions={}
  for i,r in ipairs(rows) do positions[i]={r.x,r.y} end
  local values=surface.calculate_tile_properties({ci,cj},positions)
  if not (values[ci] and values[cj]) then return false end
  for i,r in ipairs(rows) do
    r.owner=M.key(floor(values[ci][i]+0.5),floor(values[cj][i]+0.5))
  end
  return true
end
function M.sorted(t)
  local keys={}
  for name in pairs(t) do keys[#keys+1]=name end
  table.sort(keys)
  return keys
end

-- Rasterise from the canonical endpoint before reversing. This makes ties at
-- half a tile identical in either direction, including across coordinate zero.
function M.line(a,b)
  local x,y,u,v=floor(a.x),floor(a.y),floor(b.x),floor(b.y)
  local rev=x>u or (x==u and y>v)
  if rev then x,y,u,v=u,v,x,y end
  local n=max(math.abs(x-u),math.abs(y-v))
  if n>=128 then return end
  local line,parts,lookup,tiles={},{},{},{}
  for i=0,n do
    local t=i/max(1,n)
    local px,py=floor(x+(u-x)*t+0.5),floor(y+(v-y)*t+0.5)
    local cx,cy=floor(px/32),floor(py/32)
    local key=M.key(cx,cy)
    local part=lookup[key]
    if not part then
      part={x=cx,y=cy,x1=px,y1=py,x2=px+1,y2=py+1}; lookup[key]=part; parts[#parts+1]=part
    else
      part.x1,part.y1=min(part.x1,px),min(part.y1,py)
      part.x2,part.y2=max(part.x2,px+1),max(part.y2,py+1)
    end
    local idx=rev and n+1-i or i+1
    line[idx]={x=px+0.5,y=py+0.5,part=part}
    tiles[M.key(px,py)]=idx
  end
  -- Group from the same physical end in both directions. Otherwise an
  -- incomplete final group shifts every bin on the return transect.
  local groups=ceil(#line/4)
  for i,p in ipairs(line) do
    p.bin=rev and groups+1-ceil((#line+1-i)/4) or ceil(i/4)
  end
  return line,parts,tiles,rev
end
return M
