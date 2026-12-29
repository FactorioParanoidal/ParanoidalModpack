-- Local optical coordinates, projected onto the *physical* gallery floor.
-- Shape layers share one origin. Nested strips are ordered back to front.
local G={tilt=.624,radius=8.66,offset=2.35,tau=2*math.pi}
local sin,cos,min,max=math.sin,math.cos,math.min,math.max
function G.unit(x) return min(1,max(0,x)) end
function G.rgba(r,g,b,a)
  a=G.unit(a or 1)
  return {G.unit(r)*a,G.unit(g)*a,G.unit(b)*a,a}
end
function G.color(hex,a,m)
  local k=(m or 1)/255
  return G.rgba(math.floor(hex/65536)%256*k,math.floor(hex/256)%256*k,hex%256*k,a)
end
function G.mix(u,v,t,a)
  t=G.unit(t)
  local x,y=(1-t)/255,t/255
  return G.rgba(math.floor(u/65536)*x+math.floor(v/65536)*y,
    math.floor(u/256)%256*x+math.floor(v/256)%256*y,u%256*x+v%256*y,a)
end
local function project(ca,sa,r,z)
  return {r*ca,r*G.tilt*sa-(z or 0)}
end
function G.xy(a,r,z)
  return project(cos(a),sin(a),r,z)
end
-- Both the physical repair target and the discharge endpoint use this anchor.
function G.shoe(i) return G.xy((i-1)*G.tau/16,12.58,.24) end
-- Join separate strips by degenerate triangles; no solid chord across the bore.
function G.append(dst,part)
  local n=#dst
  if n>0 then dst[n+1]=dst[n];dst[n+2]=part[1];n=n+2 end
  for i=1,#part do dst[n+i]=part[i] end
end
function G.arc(inner,outer,a0,a1,n,z,z2)
  local v={}
  for i=0,n do
    local a=a0+(a1-a0)*(i/n)
    local ca,sa=cos(a),sin(a)
    v[2*i+1]=project(ca,sa,inner,z);v[2*i+2]=project(ca,sa,outer,z2 or z)
  end
  return v
end
function G.rect(x,y,w,h)
  return {{x,y},{x+w,y},{x,y+h},{x+w,y+h}}
end
function G.poly(r,c,points)
  local o=rendering.draw_polygon{surface=r.surface,target=r.origin,vertices=points,color=c,draw_on_ground=true,render_mode='game'}
  r.draws[#r.draws+1]=o
  return o
end
function G.batch(r,c,list)
  local v={}
  for _,part in ipairs(list) do
    if #v+#part>480 then G.poly(r,c,v);v={} end
    G.append(v,part)
  end
  if #v>0 then G.poly(r,c,v) end
end
return G
