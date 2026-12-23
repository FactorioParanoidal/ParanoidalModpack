-- These pseudo-fluids are GUI sprite IDs, never a packageable water variant.
local function train_icon(name, stem)
	local icon = flib.copy_prototype(data.raw.fluid.water, name, true)
	icon.icon = "__cybersyn__/graphics/icons/" .. stem .. "-train.png"
	icon.icon_size = 64
	icon.hidden, icon.auto_barrel = true, false
	icon.subgroup = "cybersyn-signal"
	return icon
end

missing_train_icon = train_icon(MISSING_TRAIN_NAME, "missing")
lost_train_icon = train_icon(LOST_TRAIN_NAME, "lost")
nonempty_train_icon = train_icon(NONEMPTY_TRAIN_NAME, "nonempty")
