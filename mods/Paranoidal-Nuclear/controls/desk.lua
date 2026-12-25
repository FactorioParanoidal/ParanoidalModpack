-- Shared immutable axial grid. Slot numbers are also used by blueprints and presets.
local D={}
local dirs={{1,0},{-1,0},{0,1},{0,-1},{1,-1},{-1,1}}
local grids={}
local function key(x,y) return (x+5)*16+y+5 end
for r=1,3 do
  local g={list={},by={},rows={}}; grids[r]=g
  for y=-r,r do
    local row={};g.rows[#g.rows+1]=row
    for x=math.max(-r,-y-r),math.min(r,-y+r) do
      local i=#g.list+1; g.list[i]={x=x,y=y,near={}};g.by[key(x,y)]=i;row[#row+1]=i
    end
  end
  for _,p in ipairs(g.list) do for _,d in ipairs(dirs) do local i=g.by[key(p.x+d[1],p.y+d[2])];if i then p.near[#p.near+1]=i end end end
end
function D.rows(t) return grids[t].rows end
function D.geometry(t) return grids[t].list end
function D.copy(v) local c={};for k,x in pairs(v) do c[k]=type(x)=='table' and D.copy(x) or x end;return c end
local patterns={
  factory={'FRCFF.F','FCFCFRFFRFFCFFCFCFR','RFFCFFCFRFCFRFFCFRFFCFRFFCFRFCFRFFRFF'},
  power={'F.CFRFF','CRFFFXFFCFFCFFCFCFR','XFFRFFCFCFCFXFFRFCFFCFRFFCFRFCFRFFRFF'},
  economy={'FFCFR.F','FRFCFXFFCFFCFFCFCFR','XFFRFFCFRFCFXFFCFCFFCFRFFCFRFCFRFFRFF'}
}
local parts={F='fuel',C='cool',R='rod',X='reflect',['.']='empty'}
function D.preset(t,name)
  local layout={}
  for code in patterns[name or 'factory'][t]:gmatch('.') do layout[#layout+1]=parts[code] end
  return layout
end
return D
