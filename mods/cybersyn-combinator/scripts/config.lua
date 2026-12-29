local constants = require "scripts.constants"
local startup = settings.startup

local slot_count_wagon = tonumber(startup[constants.SETTINGS.SLOT_COUNT_WAGON].value)

if not slot_count_wagon then
  error("количество слотов вагона не является допустимым числом")
end

--- @class CybersynSignal
--- @field slot uint
--- @field default integer
--- @field emit_setting string
--- @field min integer
--- @field max integer

local config = {
  --- @type table<string, CybersynSignal>
  cs_signals = {
    [constants.SETTINGS.CS_REQUEST_THRESHOLD] = {
      emit_setting = constants.SETTINGS.EMIT_DEFAULT_REQUEST_THRESHOLD,
      slot = 1,
      default = 2000,
      min = 1,
      max = constants.INT32_MAX
    },
    [constants.SETTINGS.CS_FLUID_REQUEST_THRESHOLD] = {
      emit_setting = constants.SETTINGS.EMIT_DEFAULT_FLUID_REQUEST_THRESHOLD,
      slot = 5,
      default = 0,
      min = 1,
      max = constants.INT32_MAX
    },
    [constants.SETTINGS.CS_LOCKED_SLOTS] = {
      emit_setting = constants.SETTINGS.EMIT_DEFAULT_LOCKED_SLOTS,
      slot = 2,
      default = 0,
      min = 0,
      max = slot_count_wagon
    },
    [constants.SETTINGS.CS_RESERVED_FLUID_CAPACITY] = {
      emit_setting = constants.SETTINGS.EMIT_DEFAULT_RESERVED_FLUID_CAPACITY,
      slot = 4,
      default = 0,
      min = 0,
      max = constants.INT32_MAX
    },
    [constants.SETTINGS.CS_PRIORITY] = {
      emit_setting = constants.SETTINGS.EMIT_DEFAULT_PRIORITY,
      slot = 3,
      default = 0,
      min = constants.INT32_MIN,
      max = constants.INT32_MAX
    }
  }
}

return config
