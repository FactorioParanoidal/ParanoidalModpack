-- Each compilation owns its definitions. Keep names, insertion order and
-- numeric spellings stable: they are part of the existing map generator.
local M={}
function M.new()
  local defs,defined={},{}
  local function define(prototype)
    assert(not defined[prototype.name],"RSO: имя шума задано дважды: "..prototype.name)
    defined[prototype.name]=true
    defs[#defs+1]=prototype
  end
  local function expression(name,text)
    define{type="noise-expression",name=name,expression=text}
  end
  local function noise_function(name,parameters,text)
    define{type="noise-function",name=name,parameters=parameters,expression=text}
  end
  return defs,defined,define,expression,noise_function
end
function M.num(v)
  if type(v)~="number" then return v end
  if v==math.floor(v) and math.abs(v)<2^31 then return string.format("%d",v) end
  return string.format("%.10g",v)
end
return M
