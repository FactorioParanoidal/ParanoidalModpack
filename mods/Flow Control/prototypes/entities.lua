local copy = util.table.deepcopy
local function empty_sprite()
  return {filename = "__core__/graphics/empty.png", size = 1, frame_count = 1}
end
local pipe = data.raw["pipe"]["pipe"]
local sprites = pipepictures()
local function fitting_pictures(north, east, south, west)
  return {
    picture = {north = copy(sprites[north]), east = copy(sprites[east]),
      south = copy(sprites[south]), west = copy(sprites[west])},
    gas_flow = empty_sprite(), fluid_background = empty_sprite(),
    window_background = empty_sprite(), flow_sprite = empty_sprite(),
  }
end

-- Pipe Elbow ****************************************************************************
local pipe_elbow = copy(data.raw["storage-tank"]["storage-tank"]) 
pipe_elbow.name = "pipe-elbow"
pipe_elbow.icon = "__Flow Control__/graphics/icon/pipe-elbow.png"
pipe_elbow.icon_size = 64
pipe_elbow.icons = nil -- a reskinned storage tank brings an icons list, which would override icon
pipe_elbow.minable = copy(pipe.minable)
pipe_elbow.corpse = "pipe-remnants"
pipe_elbow.max_health = pipe.max_health
pipe_elbow.resistances = copy(pipe.resistances)
pipe_elbow.fast_replaceable_group = pipe.fast_replaceable_group
pipe_elbow.next_upgrade = nil -- Make sure it's empty for mods that might add an upgrade to the storage tank
pipe_elbow.placeable_by = {item = "pipe", count = 1}
pipe_elbow.collision_box = copy(pipe.collision_box)
pipe_elbow.selection_box = {{-0.35, -0.35}, {0.5, 0.5}}
pipe_elbow.dying_explosion = copy(pipe.dying_explosion)
pipe_elbow.friendly_map_color = {69,130,165}
pipe_elbow.water_reflection = nil
pipe_elbow.icon_draw_specification = copy(pipe.icon_draw_specification)
pipe_elbow.fluid_box =
{
  volume = 100,
  pipe_covers = pipecoverspictures(),
  pipe_connections =
  {
    { direction = defines.direction.east,   position = {0, 0}, hide_connection_info = true },
    { direction = defines.direction.south,  position = {0, 0}, hide_connection_info = true }
  },
}
pipe_elbow.two_direction_only = false
pipe_elbow.pictures = fitting_pictures("corner_down_right", "corner_down_left", "corner_up_left", "corner_up_right")
pipe_elbow.circuit_wire_max_distance = 0
pipe_elbow.working_sound = nil

-- Pipe Junction *************************************************************************
local pipe_junction = copy(pipe_elbow)
pipe_junction.name = "pipe-junction"
pipe_junction.icon = "__Flow Control__/graphics/icon/pipe-junction.png"
pipe_junction.selection_box = {{-0.5, -0.35}, {0.5, 0.5}}
pipe_junction.fluid_box.pipe_connections =
{
  { direction = defines.direction.east, position = {0, 0}, hide_connection_info = true },
  { direction = defines.direction.west, position = {0, 0}, hide_connection_info = true },
  { direction = defines.direction.south, position = {0, 0}, hide_connection_info = true }
}
pipe_junction.pictures = fitting_pictures("t_down", "t_left", "t_up", "t_right")

-- Pipe Straight *************************************************************************
local pipe_straight = copy(pipe_elbow)
pipe_straight.name = "pipe-straight"
pipe_straight.icon = "__Flow Control__/graphics/icon/pipe-straight.png"
pipe_straight.selection_box = {{-0.35, -0.5}, {0.35, 0.5}}
pipe_straight.fluid_box.pipe_connections =
{
  { direction = defines.direction.north, position = {0, 0}, hide_connection_info = true },
  { direction = defines.direction.south, position = {0, 0}, hide_connection_info = true }
}
pipe_straight.pictures = fitting_pictures("straight_vertical", "straight_horizontal", "straight_vertical", "straight_horizontal")

data:extend(
{
  pipe_elbow,
  pipe_junction,
  pipe_straight
})
