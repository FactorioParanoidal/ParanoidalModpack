local animations = data.raw.character.character.animations

-- Armor sheets use eight movement directions but eighteen single-frame gun poses.
local function add_suit(armor, width, idle, dig, walk, gun, idle_speed, dig_frames, dig_speed)
	local function sheet(file, frames, speed, armed)
		local sprite = {
			filename = "__Yuoki__/graphics/armor/" .. file,
			width = width, height = 100, shift = { 0.13, -0.25 },
			direction_count = armed and 18 or 8, frame_count = frames, animation_speed = speed,
		}
		if not armed then sprite.axially_symmetrical = false end
		return sprite
	end

	animations[#animations + 1] = {
		armors = { armor },
		idle = sheet(idle, 16, idle_speed),
		idle_with_gun = sheet(idle, 16, idle_speed),
		mining_with_tool = sheet(dig, dig_frames, dig_speed),
		running = sheet(walk, 22),
		running_with_gun = sheet(gun, 1, nil, true),
	}
end

add_suit("yi_walker_a", 80, "robo1_idle.png", "robo1_dig.png", "robo1_walk.png", "robo1_walk_gun.png", 0.15, 16, 0.6)
add_suit("yi_armor_gray", 80, "armor2_idle_sheet.png", "armor2_dig.png", "armor2_walk_sheet.png", "armor2_walk_gun.png", 0.15, 1, 0.1)
add_suit("yi_armor_red", 80, "cb3_idle_sheet.png", "cb3_dig.png", "cb3_walk_sheet.png", "cb3_walk_gun.png", 0.15, 1, 0.1)
add_suit("yi_walker_c", 90, "cb4_idle_sheet.png", "cb4_dig_sheet.png", "cb4_walk_sheet.png", "cb4_gun_sheet.png", 0.15, 1, 0.1)
add_suit("yi_armor_gold", 80, "cb5_idle_sheet.png", "cb5_dig_sheet.png", "cb5_walk_sheet.png", "cb5_gun_sheet.png", 0.1, 1, 0.1)
