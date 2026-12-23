-- Inputs to multi-octave noise to replicate 0.15 terrain
-- (ignoring that it won't match due to shifting having changed)
-- Roughness scale=0.125000, seed=9, amplitude=0.325000
-- Elevation scale=0.500000, seed=8, amplitude=6000.000000

-- TODO: Use actual noise layer indexes for seeds instead of hard-coding

data:extend({
  {
    type = "noise-function",
    name = "ab_clamp_moisture",
    parameters = {"input"},
    expression = "clamp(input, 0, 1)",
  },
  {
    type = "noise-function",
    name = "ab_clamp_temperature",
    parameters = {"input"},
    expression = "clamp(input, -20, 150)",
  },
  {
    type = "noise-function",
    name = "ab_clamp_aux",
    parameters = {"input"},
    expression = "clamp(input, 0, 1)",
  },
  {
    type = "noise-function",
    name = "ab_mimic_peak_dimension",
    parameters = {"input","optimal","range","max_range"},
    expression = "clamp((abs(input - optimal) - range) * (1/(max_range-range)) ,0,1)"
  },
  {
    type = "noise-function",
    name = "ab_mimic_peak_dimension_w_top",
    parameters = {"input","optimal","range","max_range", "top_priority"},
    expression = "clamp((abs(min(top_priority, input) - optimal) - range) * (1/(max_range-range)) ,0,1)"
  },
  {
    type = "noise-function",
    name = "ab_sharpness_function",
    parameters = {"value","sharpness"},
    expression = "clamp((clamp(value,0,1)-(sharpness/2))*(1/(1-(sharpness-0.01))),0,1)"
  }
})
--[[
local function clamp_moisture(raw_moisture)
  return noise.clamp(raw_moisture, 0, 1)
end

local function clamp_temperature(raw_temperature)
  return noise.clamp(raw_temperature, -20, 150)
end

local function clamp_aux(raw_aux)
  return noise.clamp(raw_aux, 0, 1)
end
]]

--[[ not used?
local average_sea_level_temperature = 15
local elevation_temperature_gradient = 0 -- -0.5 might be a good value to start with if you want to try correlating temperature with elevation
]]

data:extend({
  {
    type = "autoplace-control",
    name = "hot",
    order = "z-a",
    category = "terrain",
    richness = true,
  },
  --[[{
    type = "noise-expression",
    name = "control:hot:frequency",
    expression = noise.to_noise_expression(1)
  },
  {
    type = "noise-expression",
    name = "control:hot:bias",
    expression = noise.to_noise_expression(0)
  },]]
  {
    type = "autoplace-control",
    name = "cold",
    order = "z-b",
    category = "terrain",
    richness = true,
  },
  --[[
  {
    type = "noise-expression",
    name = "control:cold:frequency",
    expression = noise.to_noise_expression(1)
  },
  {
    type = "noise-expression",
    name = "control:cold:bias",
    expression = noise.to_noise_expression(0)
  },]]
})

data:extend({
  {
    type = "noise-expression",
    name = "temperature",
    intended_property = "temperature",
    expression = "ab_clamp_temperature(combined + volcanic_hotspots)",
    local_expressions = {
      cold = "var('control:cold:size')",
      hot = "var('control:hot:size')",
      average = "50 - 125 * cold / 6 + 125 * hot / 6",
      range = "50 * (clamp(cold, 0, 1) / 2 + cold / 10) + 50 * (clamp(hot, 0, 1) / 2 + hot / 10)",
      base = "average + range * clamp(0.25 * main_noise, -1, 1)",
      base_x = "x * (var('control:cold:frequency') + var('control:hot:frequency')) / 2",
      base_y = "y * (var('control:cold:frequency') + var('control:hot:frequency')) / 2",
      main_noise = "quick_multioctave_noise{x=base_x,y=base_y,seed0=map_seed,seed1=5,octaves=11,\z
                                            offset_y=40000,\z
                                            octave_output_scale_multiplier=1.4,\z
                                            octave_input_scale_multiplier=0.5,\z
                                            input_scale=1/32,\z
                                            output_scale=1/20\z
                                            }",
      hot_x = "x * var('control:hot:frequency')",
      hot_y = "y * var('control:hot:frequency')",
      hotspots = "(clamp(hot,  0, 1) / 2 + hot  / 10) * 40 * clamp(-0.45 + hot / 6 + hotspots_noise, 0, 4)",
      hotspots_noise = "quick_multioctave_noise{x=hot_x,y=hot_y,seed0=map_seed,seed1=5,octaves=10,\z
                                                offset_x=40000,\z
                                                octave_output_scale_multiplier=1.5,\z
                                                octave_input_scale_multiplier=0.5,\z
                                                input_scale=1/8,\z
                                                output_scale=1/20\z
                                                }",
      cold_x = "x * var('control:cold:frequency')",
      cold_y = "y * var('control:cold:frequency')",
      coldspots = "(clamp(cold,  0, 1) / 2 + cold  / 10) * 40 * clamp(-0.45 + cold / 6 + coldspots_noise, 0, 4)",
      coldspots_noise = "quick_multioctave_noise{x=cold_x,y=cold_y,seed0=map_seed,seed1=5,octaves=10,\z
                                                offset_x=-40000,\z
                                                octave_output_scale_multiplier=1.5,\z
                                                octave_input_scale_multiplier=0.5,\z
                                                input_scale=1/30,\z
                                                output_scale=1/20\z
                                                }",
      combined = "clamp(base - coldspots + hotspots, -50, 110)",-- slice off the lava peaks
      volcanic_area = "clamp(combined - 100, 0, 10)",
      volcanic_hotspots = "clamp(0.5 + volcanic_hotspots_noise, 0, 10) * volcanic_area * 4", -- 0 - 40
      volcanic_hotspots_noise =  "quick_multioctave_noise{x=x,y=y,seed0=map_seed,seed1=5,octaves=6,\z
                                                          octave_output_scale_multiplier=1.5,\z
                                                          octave_input_scale_multiplier=0.5,\z
                                                          input_scale=1,\z
                                                          output_scale=1/20\z
                                                          }",
    }
  },
  {
    type = "noise-expression",
    name = "moisture",
    intended_property = "moisture",
    expression = "ab_clamp_moisture(0.5\z
                                    + 2.2 * var('control:moisture:bias')\z
                                    + 2.5 * quick_multioctave_noise{x=x*var('control:moisture:frequency'),\z
                                                                    y=y*var('control:moisture:frequency'),\z
                                                                    offset_x=30000,\z
                                                                    octaves=8,\z
                                                                    seed0=map_seed,\z
                                                                    seed1=6,\z
                                                                    octave_output_scale_multiplier=0.5,\z
                                                                    octave_input_scale_multiplier=3,\z
                                                                    input_scale=1/2000,\z
                                                                    output_scale=1/8\z
                                    })"
  },
  --[[(seed0,seed1,octaves,octave_output_scale_multiplier,octave_input_scale_multiplier,output_scale0,input_scale0)(x,y,inscale,outscale)
  {
    type = "noise-expression",
    name = "moisture",
    intended_property = "moisture",
    expression = noise.define_noise_function( function(x,y,tile,map)
      x = x * noise.var("control:moisture:frequency") + 30000 -- Move the point where 'fractal similarity' is obvious off into the boonies
      y = y * noise.var("control:moisture:frequency")
      local raw_moisture =
        0.5
        + 2.5 * make_multioctave_noise_function(map.seed, 6, 8, 0.5, 3)(x,y,1/2000,1/8)
        + 2.2 * noise.var("control:moisture:bias")
      return clamp_moisture(raw_moisture)
    end)
  },
  ]]
  {
    type = "noise-expression",
    name = "aux",
    intended_property = "aux",
    expression = "ab_clamp_aux(     0.45\z
                                    + 2.2 * var('control:aux:bias')\z
                                    + 2.2 * quick_multioctave_noise{x=x*var('control:aux:frequency'),\z
                                                                    y=y*var('control:aux:frequency'),\z
                                                                    offset_x=20000,\z
                                                                    octaves=8,\z
                                                                    seed0=map_seed,\z
                                                                    seed1=7,\z
                                                                    octave_output_scale_multiplier=0.5,\z
                                                                    octave_input_scale_multiplier=3,\z
                                                                    input_scale=1/5000,\z
                                                                    output_scale=1/4\z
                                    })"
  },
  --[[(seed0,seed1,octaves,octave_output_scale_multiplier,octave_input_scale_multiplier,output_scale0,input_scale0)(x,y,inscale,outscale)
  {
    type = "noise-expression",
    name = "aux",
    intended_property = "aux",
    expression = noise.define_noise_function( function(x,y,tile,map)
      x = x * noise.var("control:aux:frequency") + 20000 -- Move the point where 'fractal similarity' is obvious off into the boonies
      y = y * noise.var("control:aux:frequency")
      local raw_aux =
        0.45 -- slight bias to normal
        + 2.2 * make_multioctave_noise_function(map.seed, 7, 8, 0.5, 3)(x,y,1/5000,1/4)
        + 2.2 * noise.var("control:aux:bias")
      return clamp_aux(raw_aux)
    end)
  },]]
})
