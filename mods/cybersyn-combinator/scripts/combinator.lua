local constants = require "scripts.constants"
local config = require "scripts.config"
local same_signal = require("scripts.cc_util").same_filter_signal
local log = require("scripts.logger").combinator.class

--- @type Signal
--- @diagnostic disable-next-line assign-type-mismatch
local EMPTY_SIGNAL = { signal = nil, count = 0 }

local CYBERSYN_SECTION_ID = 2
local NETWORK_SECTION_ID = 3

--- @class CybersynCombinator
--- @field entity LuaEntity
local CC = {
  CYBERSYN_SECTION_ID = CYBERSYN_SECTION_ID,
  NETWORK_SECTION_ID = NETWORK_SECTION_ID
}

local CC_meta = {
  __index = CC
}

script.register_metatable("CybersynCombinator_meta", CC_meta)

--- @param name string?
--- @return boolean
local function should_emit_default(name)
  local is_r = name == constants.SETTINGS.CS_REQUEST_THRESHOLD
  local is_fr = name == constants.SETTINGS.CS_FLUID_REQUEST_THRESHOLD
  local is_p = name == constants.SETTINGS.CS_PRIORITY
  local is_l = name == constants.SETTINGS.CS_LOCKED_SLOTS
  local is_f = name == constants.SETTINGS.CS_RESERVED_FLUID_CAPACITY
  local e_r = settings.global[constants.SETTINGS.EMIT_DEFAULT_REQUEST_THRESHOLD].value
  local e_fr = settings.global[constants.SETTINGS.EMIT_DEFAULT_FLUID_REQUEST_THRESHOLD].value
  local e_p = settings.global[constants.SETTINGS.EMIT_DEFAULT_PRIORITY].value
  local e_l = settings.global[constants.SETTINGS.EMIT_DEFAULT_LOCKED_SLOTS].value
  local e_f = settings.global[constants.SETTINGS.EMIT_DEFAULT_RESERVED_FLUID_CAPACITY].value

  return (is_r and e_r == true)
      or (is_fr and e_fr == true)
      or (is_p and e_p == true)
      or (is_l and e_l == true)
      or (is_f and e_f == true)
end

--- @param entity LuaEntity
--- @param sort_all boolean? `true` if all signals should be sorted, otherwise `false` or `nil`.
--- @param paste_source LuaEntity? Same-prototype source of a completed settings paste.
--- @return CybersynCombinator
function CC:new(entity, sort_all, paste_source)
  if not entity or not entity.valid then
    log:error("new: сущность должна быть действительной")
    error("CybersynCombinator:new: сущность должна быть действительной")
  end
  local name = entity.name == "entity-ghost" and entity.ghost_name or entity.name
  if name ~= constants.ENTITY_NAME then
    log:error("new: ожидалась действительная сущность типа ", constants.ENTITY_NAME, "; передано ", entity.name, " .")
    error("CybersynCombinator:new: сущность должна быть экземпляром " .. constants.ENTITY_NAME)
  end

  local instance = setmetatable({ entity = entity }, CC_meta)
  if paste_source then instance:bind_pasted_sections(paste_source) end
  instance:validate(sort_all)

  return instance
end

--- Ensures class instance uses the correct metatable instance
--- (the one that has been registered with the game).
---
--- The only purpose is usage in migration.
function CC:ensure_metatable()
  setmetatable(self, CC_meta)
end

--- @param sort_all boolean?
function CC:validate(sort_all)
  if not self:is_valid_entity() then return end

  self:get_or_create_section(CYBERSYN_SECTION_ID)
  self:get_or_create_section(NETWORK_SECTION_ID)
  if sort_all then self:sort_signals() end
end

--- @return boolean
function CC:is_enabled()
  if not self:is_valid_entity() then return false end
  local control = self:get_control_behavior()
  if not control then return false end
  return control.enabled
end

--- @param enabled boolean
function CC:set_enabled(enabled)
  if not self:is_valid_entity() then return end
  local control = self:get_control_behavior()
  if not control then return end
  control.enabled = enabled
end

function CC:enable() self:set_enabled(true) end

function CC:disable() self:set_enabled(false) end

function CC:is_ghost()
  return self.entity.name == "entity-ghost"
end

--- @return string
function CC:get_description()
  return self.entity.combinator_description
end

--- @param description string
function CC:set_description(description)
  self.entity.combinator_description = description
  if self:is_ghost() then
    local tags = self.entity.tags
    if tags and type(tags.description) == "string" then
      tags.description = nil
      self.entity.tags = tags
    end
  end
end

---@param control LuaConstantCombinatorControlBehavior?
---@param exclude_section LuaLogisticSection?
---@param signal_predicate fun(signal: SignalFilter): boolean
---@return LuaLogisticSection?
local function try_get_section(control, exclude_section, signal_predicate)
  if not control or not control.valid then return end
  if control.sections_count == 0 then return end
  local valid_empty_section = nil
  for _, section in pairs(control.sections) do
    if not section.valid or not section.is_manual or section == exclude_section then goto continue end
    if section.filters_count == 0 then
      if not valid_empty_section and section.group == "" and section.active and section.multiplier == 1 then
        valid_empty_section = section
      end
      goto continue
    end
    local found = false
    for _, filter in pairs(section.filters) do
      local value = filter.value
      if value and value.name then
        if not signal_predicate(value) then goto continue end
        found = true
      end
    end
    if found then return section end
    ::continue::
  end
  return valid_empty_section
end

local function is_cs_signal(signal)
  return signal.type == "virtual" and signal.quality == "normal" and
    (signal.comparator or "=") == "=" and config.cs_signals[signal.name] ~= nil
end

function CC:owns_section(section)
  if not (section and section.valid and self:is_valid_entity() and section.owner == self.entity) then return false end
  local control = self:get_control_behavior()
  return control and control.get_section(section.index) == section
end

local function same_filter(a, b)
  return same_signal(a.value, b.value) and (a.min or 0) == (b.min or 0) and a.max == b.max and
    a.minimum_delivery_count == b.minimum_delivery_count and a.import_from == b.import_from and
    (a.request_from or "planet") == (b.request_from or "planet")
end

local function matching_sections(source, dest)
  if not (dest and dest.valid and dest.is_manual) then return false end
  if source.group ~= dest.group or source.active ~= dest.active or source.multiplier ~= dest.multiplier or
    source.filters_count ~= dest.filters_count then return false end
  for i = 1, source.filters_count do
    if not same_filter(source.get_slot(i), dest.get_slot(i)) then return false end
  end
  return true
end

function CC:bind_pasted_sections(source)
  local cached = storage.combinator_sections and storage.combinator_sections[source.unit_number]
  local control = self:get_control_behavior()
  if not (cached and control and self.entity.unit_number) then return end
  local source_cc = setmetatable({entity = source}, CC_meta)
  local roles = {}
  for _, id in ipairs{CYBERSYN_SECTION_ID, NETWORK_SECTION_ID} do
    local original = cached[id]
    if source_cc:owns_section(original) then
      local dest = control.get_section(original.index)
      local other = roles[CYBERSYN_SECTION_ID]
      if dest ~= other and matching_sections(original, dest) then
        roles[id] = dest
      else
        -- An ordinal alone is not evidence that the copied section has this role.
        local match
        for _, section in ipairs(control.sections) do
          if section ~= other and matching_sections(original, section) then
            if match then match = nil; break end -- Ambiguous copy: use normal discovery.
            match = section
          end
        end
        roles[id] = match
      end
    end
  end
  -- A candidate that does not match the pasted configuration is not the old role.
  storage.combinator_sections[self.entity.unit_number] = roles
end

--- @param id integer
--- @return LuaLogisticSection? section
function CC:get_or_create_section(id)
  if not self:is_valid_entity() then return nil end
  local control = self:get_control_behavior()
  if not control then return nil end
  if not storage.combinator_sections then
    storage.combinator_sections = {}
  end
  local unit_number = self.entity.unit_number
  if not unit_number then return nil end
  if not storage.combinator_sections[unit_number] then
    storage.combinator_sections[unit_number] = {}
  end
  local section = storage.combinator_sections[unit_number][id]
  if self:owns_section(section) and section.is_manual then return section end
  if id == CYBERSYN_SECTION_ID then
    section = try_get_section(control, storage.combinator_sections[unit_number][NETWORK_SECTION_ID], is_cs_signal)
  elseif id == NETWORK_SECTION_ID then
    section = try_get_section(control, storage.combinator_sections[unit_number][CYBERSYN_SECTION_ID], function(signal)
      return signal.type == "virtual" and not config.cs_signals[signal.name]
    end)
  end
  if not section or not section.valid then
    section = control.add_section()
  end
  storage.combinator_sections[unit_number][id] = section

  if not section then
    log:error("get_or_create_section: не удалось создать секцию")
  end

  return section
end

local function find_slot(section, value, preferred)
  if preferred then
    local filter = section.get_slot(preferred)
    if same_signal(filter.value, value) then return preferred, filter end
  end
  for i, filter in pairs(section.filters) do
    if same_signal(filter.value, value) then return i, filter end
  end
end

local function free_slot(section, preferred)
  if preferred and not section.get_slot(preferred).value then return preferred end
  return section.filters_count + 1
end

local function set_slot_checked(section, slot, filter)
  if not (section.valid and section.is_manual) then return false end
  local ok, conflict = pcall(section.set_slot, slot, filter)
  if not ok then return false, type(conflict) == "string" and conflict or serpent.line(conflict) end
  if conflict ~= nil then return false, {"gui-logistic-section.conflict-error", conflict} end
  -- Nil means either a write or a silent refusal. Confirm the full stored filter.
  return section.valid and same_filter(section.get_slot(slot), filter)
end

local function set_min(section, slot, filter, value)
  filter.min = value
  if filter.max and value > filter.max then filter.max = value end
  if value ~= 0 then filter.value.comparator = "=" end
  return set_slot_checked(section, slot, filter)
end

--- @param name string
--- @return integer?
function CC:get_cs_value(name)
  if not self:is_valid_entity() then return 0 end
  if not config.cs_signals[name] then
    log:warn("get_cs_value: ", name, " не является допустимым сигналом диспетчерской сети поездов")
    return nil
  end

  local section = self:get_or_create_section(CYBERSYN_SECTION_ID)
  if not section then return nil end
  local _, filter = find_slot(section, {type = "virtual", name = name, quality = "normal"}, config.cs_signals[name].slot)
  return filter and filter.min or config.cs_signals[name].default
end

--- @param name string
--- @param value integer?
--- @return boolean success
--- @return string? error_msg
function CC:set_cs_value(name, value)
  if not self:is_valid_entity() then return false end
  if not config.cs_signals[name] then
    log:warn("set_cs_value: ", name, " не является допустимым сигналом диспетчерской сети поездов")
    return false
  end

  local cfg = config.cs_signals[name]
  local section = self:get_or_create_section(CYBERSYN_SECTION_ID)
  if not section then return false end
  local signal = {type = "virtual", name = name, quality = "normal"}
  local slot, filter = find_slot(section, signal, cfg.slot)

  if not value or value == 0 or (value == cfg.default and not should_emit_default(name)) then
    if not slot then return true end
    local ok, err = pcall(section.clear_slot, slot)
    if not ok then return false, err end
    return section.valid and find_slot(section, signal, cfg.slot) == nil
  end

  return set_min(section, slot or free_slot(section, cfg.slot), filter or {value = signal}, value)
end

--- @param name string
--- @return boolean success
--- @return string? error_msg
function CC:reset_cs_value(name)
  if not config.cs_signals[name] then
    log:warn("reset_cs_value: ", name, " не является допустимым сигналом диспетчерской сети поездов")
    return false
  end

  return self:set_cs_value(name, config.cs_signals[name].default)
end

--- @param name string
function CC:remove_cs_value(name)
  self:set_cs_value(name, nil)
end

function CC:get_item_section(index)
  if not self:is_valid_entity() then return nil end
  local control = self:get_control_behavior()
  if not control then return nil end
  return control.get_section(index)
end

function CC:get_item_section_count()
  if not self:is_valid_entity() then return 0 end
  local control = self:get_control_behavior()
  if not control then return 0 end
  self:get_or_create_section(CYBERSYN_SECTION_ID)
  self:get_or_create_section(NETWORK_SECTION_ID)
  if control.sections_count < 2 then return 0 end
  return control.sections_count - 2
end

---@param group string?
---@return LuaLogisticSection?
function CC:add_item_section(group)
  if not self:is_valid_entity() then return end
  local control = self:get_control_behavior()
  if not control or not control.valid then return end
  return control.add_section(group)
end

---@param index integer
function CC:remove_item_section(index)
  if not self:is_valid_entity() then return end
  local control = self:get_control_behavior()
  if not control or not control.valid then return end
  control.remove_section(index)
end

function CC:remove_item_sections()
  if not self:is_valid_entity() then return end
  local control = self:get_control_behavior()
  if not control or not control.valid then return end
  local cs_sec = self:get_or_create_section(CYBERSYN_SECTION_ID)
  local net_sec = self:get_or_create_section(NETWORK_SECTION_ID)
  local index = 1
  for _ = 1, control.sections_count do
    local section = control.get_section(index)
    if section == cs_sec or section == net_sec then
      index = index + 1
    else
      control.remove_section(index)
    end
  end
end

---@return fun(sections: LuaLogisticSection[], index: integer): integer?, LuaLogisticSection?
---@return LuaLogisticSection[]?
---@return integer?
function CC:iter_item_sections()
  if not self:is_valid_entity() then return function() end, nil, nil end
  local control = self:get_control_behavior()
  if not control or not control.valid then return function() end, nil, nil end
  local cs_sec = self:get_or_create_section(CYBERSYN_SECTION_ID)
  local net_sec = self:get_or_create_section(NETWORK_SECTION_ID)
  local sections = control.sections

  return function(t, k)
    k = k + 1
    local section = t[k]
    if not section then return end
    while not section.valid or section == cs_sec or section == net_sec do
      k = k + 1
      section = t[k]
      if not section then return end
    end
    return k, section
  end, sections, 0
end

---@param section_index integer?
---@param slot uint?
---@return Signal
function CC:get_item_slot(section_index, slot)
  if not section_index then return EMPTY_SIGNAL end
  if not slot then return EMPTY_SIGNAL end
  if not self:is_valid_entity() then return EMPTY_SIGNAL end
  local section = self:get_item_section(section_index)
  if not section then return EMPTY_SIGNAL end
  local filter = section.get_slot(slot)
  if not filter or not filter.value then return EMPTY_SIGNAL end
  return { signal = filter.value, count = filter.min or 0 }
end

---@param section_index integer?
---@param slot uint?
---@param signal Signal
---@return boolean success
function CC:set_item_slot(section_index, slot, signal)
  if not section_index or not slot then return false end
  local section = self:get_item_section(section_index)
  if not section then return false end
  return set_slot_checked(section, slot, {
    value = {
      type = signal.signal.type or "item",
      name = signal.signal.name,
      quality = signal.signal.quality or "normal"
    },
    min = signal.count
  })
end

---@param section_index integer?
---@param slot uint?
---@param value integer
---@return boolean success
---@return string? error
function CC:set_item_slot_value(section_index, slot, value)
  if not section_index then return false end
  if not slot then return false end
  if not self:is_valid_entity() then return false end
  local section = self:get_item_section(section_index)
  if not section then return false end
  local filter = section.get_slot(slot)
  if not filter or not filter.value then return false end
  return set_min(section, slot, filter, value)
end

---@param section_index integer?
---@param slot uint?
function CC:remove_item_slot(section_index, slot)
  if not section_index then return end
  if not slot then return end
  if not self:is_valid_entity() then return end
  local section = self:get_item_section(section_index)
  if not section then return end
  section.clear_slot(slot)
end

---@param section_index integer
function CC:clear_item_slots(section_index)
  if not self:is_valid_entity() then return end
  local control = self:get_control_behavior()
  if not control or not control.valid then return end
  local section = control.get_section(section_index)
  if not section or not section.valid then return end
  for i = section.filters_count, 1, -1 do
    section.clear_slot(i)
  end
end

---@param signal SignalID|table|string
---@param section_index integer
---@param exclude_slot uint?
---@return boolean, integer?
function CC:has_item_signal(signal, section_index, exclude_slot)
  if not self:is_valid_entity() then return false end
  if type(signal) == "string" then signal = { name = signal } end
  if not signal or not signal.name then return false end
  local section = self:get_item_section(section_index)
  if not section then return false end
  local signal_quality = signal.quality or "normal"
  local signal_type = signal.type or "item"
  for filter_index, filter in pairs(section.filters) do
    if not filter or not filter.value or filter_index == exclude_slot then goto continue end
    if filter.value.name ~= signal.name then goto continue end
    local filter_quality = filter.value.quality or "normal"
    local filter_type = filter.value.type or "item"
    if filter_quality == signal_quality and filter_type == signal_type then
      return true, filter_index
    end
    ::continue::
  end
  return false
end

--- @param slot uint?
--- @return Signal
function CC:get_network_slot(slot)
  return self:get_slot(slot, NETWORK_SECTION_ID)
end

--- @param slot uint?
--- @param signal Signal
function CC:set_network_slot(slot, signal)
  return self:set_slot(slot, signal, NETWORK_SECTION_ID)
end

--- @param slot uint?
--- @param value integer
--- @return boolean success
--- @return string? error_msg
function CC:set_network_slot_value(slot, value)
  return self:set_slot_value(slot, value, NETWORK_SECTION_ID)
end

--- @param slot uint?
function CC:remove_network_slot(slot)
  self:remove_slot(slot, NETWORK_SECTION_ID)
end

--- @return {signal: SignalFilter, count: integer, slot: integer}[]
function CC:get_network_signals()
  local signals = {}
  local section = self:get_or_create_section(NETWORK_SECTION_ID)
  if not section then return signals end
  for slot = 1, section.filters_count do
    local filter = section.get_slot(slot)
    if filter.value and filter.value.name then
      signals[#signals + 1] = {signal = filter.value, count = filter.min or 0, slot = slot}
    end
  end
  return signals
end

--- @param signal Signal
function CC:add_or_update_network_signal(signal)
  local section = self:get_or_create_section(NETWORK_SECTION_ID)
  if not section then return false end
  local value = {type = signal.signal.type or "item", name = signal.signal.name, quality = signal.signal.quality or "normal"}
  local slot, filter = find_slot(section, value)
  return set_min(section, slot or free_slot(section), filter or {value = value}, signal.count)
end

--- @private
--- @param slot uint?
--- @param section_id integer
--- @return Signal
function CC:get_slot(slot, section_id)
  if not self:is_valid_entity() then return EMPTY_SIGNAL end
  if not slot then return EMPTY_SIGNAL end
  local section = self:get_or_create_section(section_id)
  if not section then return EMPTY_SIGNAL end
  local filter = section.get_slot(slot)
  if not filter or not filter.value then return EMPTY_SIGNAL end
  return { signal = filter.value, count = filter.min or 0 }
end

--- @param slot uint?
--- @param signal Signal
--- @param section_id integer
function CC:set_slot(slot, signal, section_id)
  if not self:is_valid_entity() then return end
  if not slot then return end
  local section = self:get_or_create_section(section_id)
  if not section then return end
  local filter = {
    value = {
      type = signal.signal.type,
      name = signal.signal.name,
      ---@diagnostic disable-next-line: undefined-field
      quality = signal.signal.quality or "normal"
    },
    min = signal.count
  }
  return set_slot_checked(section, slot, filter)
end

--- @param slot uint?
--- @param value integer
--- @param section_id integer
--- @return boolean success
--- @return string? error_msg
function CC:set_slot_value(slot, value, section_id)
  if not self:is_valid_entity() then return false end
  if not slot then return false end
  local section = self:get_or_create_section(section_id)
  if not section then return false end
  local filter = section.get_slot(slot)
  if not filter or not filter.value then return false end
  filter.min = value
  if filter.max and filter.min > filter.max then
    filter.max = filter.min
  end
  if filter.value.comparator ~= "=" and filter.min ~= 0 then
    filter.value.comparator = "="
  end

  local success, error = pcall(section.set_slot, slot, filter)

  if success then return true end

  return false, type(error) == "string" and error or serpent.line(error)
end

--- @param slot uint?
--- @param section_id integer
function CC:remove_slot(slot, section_id)
  if not self:is_valid_entity() then return end
  if not slot then return end
  local section = self:get_or_create_section(section_id)
  if not section then return end
  section.clear_slot(slot)
end

--- @param section_id integer
function CC:clear_section(section_id)
  if not self:is_valid_entity() then return end
  local section = self:get_or_create_section(section_id)
  if not section then return end
  for i = section.filters_count, 1, -1 do
    section.clear_slot(i)
  end
end

--- @param signal SignalID|table|string
--- @param section_id integer
--- @param exclude_slot uint?
--- @return boolean, integer?
function CC:has_signal(signal, section_id, exclude_slot)
  if not self:is_valid_entity() then return false end
  if type(signal) == "string" then signal = { name = signal } end
  if not signal or not signal.name then return false end
  local section = self:get_or_create_section(section_id)
  if not section then return false end
  local signal_quality = signal.quality or "normal"
  for filter_index, filter in pairs(section.filters) do
    if not filter or not filter.value or filter_index == exclude_slot then goto continue end
    if filter.value.name ~= signal.name then goto continue end
    local filter_quality = filter.value.quality or "normal"
    if filter_quality == signal_quality then return true, filter_index end
    ::continue::
  end
  return false
end

--- @private
function CC:is_valid_entity()
  return self.entity and self.entity.valid
end

--- @private
--- @return LuaConstantCombinatorControlBehavior?
function CC:get_control_behavior()
  if not self:is_valid_entity() then
    log:warn("get_control_behavior: сущность недействительна")
    return nil
  end
  local control = self.entity.get_or_create_control_behavior()
  if not control then
    log:warn("get_control_behavior: поведение контроллера равно nil")
    return nil
  end
  if control.type ~= defines.control_behavior.type.constant_combinator then
    log:warn("get_control_behavior: неожиданный тип. ожидался constant combinator, получен ", control.type)
    return nil
  end

  return control --[[@as LuaConstantCombinatorControlBehavior]]
end

-- Sorting is a preserving move, not an edit of shared or weighted rules.
local function plain_section(section)
  return section.valid and section.is_manual and section.group == "" and section.active and section.multiplier == 1
end

local function move_virtual_signal(source, slot, cs_sec, net_sec)
  local filter = source.get_slot(slot)
  local signal = filter.value
  if not (signal and signal.type == "virtual" and filter.min and filter.min ~= 0 and signal.quality and
    (signal.comparator or "=") == "=") then return end
  if filter.max or filter.minimum_delivery_count or filter.import_from or
    (filter.request_from and filter.request_from ~= "planet") then return end
  local cfg = config.cs_signals[signal.name]
  if cfg and not is_cs_signal(signal) then return end
  local dest = cfg and cs_sec or net_sec
  if not plain_section(dest) then return end
  local preferred = cfg and cfg.slot
  local dest_slot, existing = find_slot(dest, signal, preferred)
  local count = (existing and existing.min or 0) + filter.min
  -- Do not fold a zero into a possibly removed/native empty filter, or overflow int32.
  if count == 0 or count < constants.INT32_MIN or count > constants.INT32_MAX or
    (existing and existing.max and count > existing.max) then return end
  local replacement = existing or {value = signal}
  replacement.min = count
  if set_slot_checked(dest, dest_slot or free_slot(dest, preferred), replacement) and source.valid and
    same_filter(source.get_slot(slot), filter) then
    source.clear_slot(slot)
  end
end

function CC:sort_signals()
  log:debug("Выполняется сортировка")
  if not self:is_valid_entity() then return end
  local control = self:get_control_behavior()
  if not control then return end

  local cs_sec = self:get_or_create_section(CYBERSYN_SECTION_ID)
  local net_sec = self:get_or_create_section(NETWORK_SECTION_ID)

  if not cs_sec or not net_sec then
    log:error("sort_signals: не удалось получить секции")
    return
  end

  for _, section in pairs(control.sections) do
    if section ~= cs_sec and section ~= net_sec and plain_section(section) then
      for slot = section.filters_count, 1, -1 do
        move_virtual_signal(section, slot, cs_sec, net_sec)
      end
    end
  end

  for index = control.sections_count, 1, -1 do
    local section = control.get_section(index)
    if section and section ~= cs_sec and section ~= net_sec and plain_section(section) and section.filters_count == 0 then
      control.remove_section(index)
    end
  end
end

--- @private
--- @return boolean
function CC:needs_sorting()
  if not self:is_valid_entity() then return false end
  local control = self:get_control_behavior()
  if not control then return false end
  self:get_or_create_section(CYBERSYN_SECTION_ID)
  self:get_or_create_section(NETWORK_SECTION_ID)

  return control.sections_count > 2
end

return CC
