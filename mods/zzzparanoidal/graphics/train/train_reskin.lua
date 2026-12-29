-- Each reskin owns its tables: later mods copy these locomotives and can
-- change the wheel or smoke layers independently. Keep the 128 views in order.
local function reskin(locomotive, rotated)
	locomotive.pictures = { rotated = rotated }
	locomotive.wheels = {
		rotated = {
			priority = "very-low",
			width = 1,
			height = 1,
			direction_count = 1,
			filenames = { "__base__/graphics/entity/train-wheel/train-wheel-1.png" },
			line_length = 1,
			lines_per_file = 1,
		},
	}
	locomotive.water_reflection = nil
	locomotive.allow_manual_color = false
end

local function diesel(locomotive, files, frequency, height, y)
	reskin(locomotive, {
		priority = "very-low",
		width = 512,
		height = 512,
		direction_count = 128,
		filenames = files,
		line_length = 4,
		lines_per_file = 4,
		shift = { 0, -1.125 },
		scale = 0.5,
	})
	locomotive.energy_source.smoke[1] = {
		name = "train-smoke",
		deviation = { 0.3, 0.3 },
		frequency = frequency,
		position = { 0, y },
		starting_frame = 0,
		starting_frame_deviation = 60,
		height = height,
		height_deviation = 0.5,
		starting_vertical_speed = 0.2,
		starting_vertical_speed_deviation = 0.1,
	}
end

local locomotives = data.raw.locomotive
if settings.startup["res_loc_1"].value then
	diesel(locomotives.locomotive, {
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-0.png",
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-1.png",
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-2.png",
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-3.png",
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-4.png",
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-5.png",
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-6.png",
		"__zzzparanoidal__/graphics/train/t1/se_cbl_sheet-7.png",
	}, 300, 3, -2.75)
end
if settings.startup["res_loc_2"].value then
	diesel(locomotives["bob-locomotive-2"], {
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-0.png",
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-1.png",
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-2.png",
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-3.png",
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-4.png",
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-5.png",
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-6.png",
		"__zzzparanoidal__/graphics/train/t2/se_wt580of_sheet-7.png",
	}, 200, 2, -2.75)
end
if settings.startup["res_loc_3"].value then
	diesel(locomotives["bob-locomotive-3"], {
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-0.png",
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-1.png",
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-2.png",
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-3.png",
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-4.png",
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-5.png",
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-6.png",
		"__zzzparanoidal__/graphics/train/t3/LOK_D1_sheet-7.png",
	}, 100, 3, 0)
end

local electric = locomotives["bet-locomotive"]
if not electric then return end
if settings.startup["res_loc_e"].value then
	reskin(electric, {
		priority = "very-low",
		width = 256,
		height = 256,
		direction_count = 128,
		filenames = {
			"__zzzparanoidal__/graphics/train/electric/kurts_sheet-0.png",
			"__zzzparanoidal__/graphics/train/electric/kurts_sheet-1.png",
		},
		line_length = 8,
		lines_per_file = 8,
		shift = { 0.42, -1.125 },
	})
end

-- BET's engine and brakes are independent of the optional visual reskin.
electric.working_sound = table.deepcopy(electric.working_sound or {})
electric.working_sound.sound = { filename = "__BatteryElectricTrain__/sounds/bet-locomotive.ogg", volume = 0.8 }
electric.working_sound.deactivate_sound = { filename = "__BatteryElectricTrain__/sounds/bet-locomotive-deactivate.ogg", volume = 0.8 }
-- Убираем «тормозной пар», но оставляем звук.
electric.stop_trigger = {
	{
		type = "play-sound",
		sound = { filename = "__base__/sound/train-breaks.ogg", volume = 0.3 },
	},
	{
		type = "play-sound",
		sound = {
			{ filename = "__base__/sound/train-brake-screech-1.ogg", volume = 0.3 },
			{ filename = "__base__/sound/train-brake-screech-2.ogg", volume = 0.3 },
		},
	},
}
