-- Short exposures only. No handles left in storage, no map tags, no reveal
-- for other forces. All coordinates in a drawing are local to the ruin.
local paper = { 1, 0.96, 0.81 }
return function(r, force, lifetime)
  local g, s, f, ttl = {}, r.surface, { force }, lifetime or 60*45
  local function at(x, y) return { r.x+x, r.y+y } end
  function g.line(x, y, u, v, c, w)
    rendering.draw_line{surface=s, forces=f, from=at(x,y), to=at(u,v), color=c or paper,
      width=w or 3, time_to_live=ttl}
  end
  function g.path(t, c, w)
    for i=3,#t,2 do g.line(t[i-2], t[i-1], t[i], t[i+1], c, w) end
  end
  function g.dot(x, y, radius, c, open)
    rendering.draw_circle{surface=s, forces=f, target=at(x,y), radius=radius, color=c or paper,
      filled=not open, width=3, time_to_live=ttl}
  end
  function g.text(x, y, text, c, scale)
    rendering.draw_text{surface=s, forces=f, target=at(x,y), text=text, alignment="center",
      vertical_alignment="middle", color=c or paper, scale=scale or 1.15, time_to_live=ttl}
  end
  return g
end
