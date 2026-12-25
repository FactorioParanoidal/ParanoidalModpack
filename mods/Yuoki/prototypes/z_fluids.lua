-- Yuoki process fluids (fMT-Export © YT). MF is a pressurised working fluid;
-- barrels would discard its temperature and therefore its stored energy.
local function fluid(name, file, max_temp, base, flow, order, fields)
	local p = fields or {}
	p.type, p.name = "fluid", name
	p.icon, p.icon_size = "__Yuoki__/graphics/icons/" .. file, 64
	p.default_temperature, p.max_temperature = p.default_temperature or 20, max_temp
	p.heat_capacity, p.base_color, p.flow_color = p.heat_capacity or "1kJ", base, flow
	p.order, p.subgroup = order, p.subgroup or "y-fluid"
	return p
end

data:extend({
	fluid("y-con_water", "h2o_c2_icon.png", 100, {r=1, g=1, b=0.2}, {r=0.9, g=0.9, b=0.2}, "y", {subgroup = "y-ammo"}),
	fluid("y-liquid-uc2", "liquid_a2.png", 250, {r=0.3, g=0, b=0.4}, {r=0.4, g=0, b=0.5}, "y"),
	fluid("y-mechanical-force", "mf-1.png", 500, {r=1, g=1, b=1}, {r=1, g=1, b=1}, "a", {
		default_temperature = 10, heat_capacity = "6kJ", auto_barrel = false,
	}),
	fluid("y_emulsion", "liquid_air_icon.png", 50, {r=0.8, g=0.5, b=0.7}, {r=0.9, g=0.6, b=0.8}, "f"),
	fluid("y_hydrogen", "obs/hydrogen_i32.png", 100, {r=0.3, g=0.6, b=0.3}, {r=0.2, g=0.7, b=0.4}, "a"),
	fluid("y_richemulsion", "hydraulik-fluid.png", 50, {r=0.7, g=0.7, b=0}, {r=0.8, g=0.7, b=0.1}, "a"),
	fluid("y_syngas_raw", "obs/h2o_c_icon.png", 100, {r=0.7, g=0, b=0.7}, {r=0.6, g=0, b=0.6}, "a"),
})
