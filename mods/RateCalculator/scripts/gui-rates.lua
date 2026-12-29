local flib_dictionary = require("__flib__.dictionary")
local flib_format = require("__flib__.format")
local flib_gui = require("__flib__.gui")
local flib_math = require("__flib__.math")

local fluid_rates = require("scripts.fluid-rates")
local gui_util = require("scripts.gui-util")

--- @alias DisplayCategory
--- | "products"
--- | "intermediates"
--- | "ingredients"

--- @alias GenericPrototype LuaEntityPrototype|LuaFluidPrototype|LuaItemPrototype

--- @class RatesDisplayData: Rates
--- @field category DisplayCategory
--- @field path SpritePath
--- @field sorting_rate double
--- @field completed boolean
--- @field is_watts boolean
--- @field machine_count_multiplier? number Absent on old displays with pre-scaled counts.

--- @alias CategoryDisplayData table<DisplayCategory, RatesDisplayData>
--- @alias DisplayDataLookup table<string, RatesDisplayData>

local colors = {
  green = "150,255,150",
  red = "255,150,150",
  white = "255,255,255",
}

--- @param amount number
--- @param prefer_si boolean
--- @param positive_prefix boolean
--- @return string
local function format_number(amount, prefer_si, positive_prefix)
  local formatted = ""
  if prefer_si or math.abs(amount) >= 10000 then
    formatted = flib_format.number(amount, true)
  else
    local precision = 0.001
    if math.abs(amount) >= 1000 then
      precision = 1
    elseif math.abs(amount) >= 100 then
      precision = 0.1
    elseif math.abs(amount) >= 10 then
      precision = 0.01
    end
    formatted = flib_format.number(flib_math.round(amount, precision))
  end
  if positive_prefix and amount > 0 then
    formatted = "+" .. formatted
  end
  return formatted
end

--- @param counts MachineCounts
--- @param multiplier? number Only hover text includes counts.
--- @return string
local function build_machine_icons(counts, multiplier)
  local parts = {}
  for name, count in pairs(counts) do
    parts[#parts + 1] = "[entity=" .. name .. "] "
    if multiplier then
      parts[#parts + 1] = format_number(count * multiplier, false, false) .. "  "
    end
  end
  return table.concat(parts)
end

--- @param rate Rate
--- @param color string
--- @param label LocalisedString
--- @param suffix LocalisedString
local function build_rate_tooltip(rate, color, label, suffix)
  return {
    "gui.rcalc-colored-caption",
    {
      "",
      {
        "gui.rcalc-tooltip-entry",
        label,
        { "", format_number(rate.rate, false, false), suffix },
      },
      {
        "gui.rcalc-parenthesized-caption",
        {
          "gui.rcalc-machines-caption",
          { "", format_number(rate.rate / rate.machines, false, false), suffix },
          {
            "gui.rcalc-caption-with-suffix",
            format_number(rate.machines, false, false),
            { "gui.rcalc-machines" },
          },
        },
      },
    },
    color,
  }
end

--- @param num number
--- @return string
local function get_net_color(num)
  if num > 0 then
    return colors.green
  elseif num < 0 then
    return colors.red
  else
    return colors.white
  end
end

--- @param e EventData.on_gui_click
local function on_completion_checkbox_checked(e)
  local self = storage.gui[e.player_index]
  if not self then
    return
  end
  local set = self.sets[self.selected_set_index]
  if set then
    set.completed[e.element.name] = e.element.state or nil
  end
end

local function recipe_book_available()
  local api = remote.interfaces["RecipeBook"]
  return api and api.version and api.open_page and remote.call("RecipeBook", "version") == 5
end

--- @param e EventData.on_gui_click
local function on_rates_flow_clicked(e)
  if not e.alt or not e.element.valid then return end
  local self = storage.gui[e.player_index]
  local data = self and self.display_data_lookup[e.element.name]
  if not data or not recipe_book_available() then return end
  local prototype = prototypes[data.type][data.name]
  if prototype then
    remote.call("RecipeBook", "open_page", e.player_index, prototype)
  end
end

--- @param e EventData.on_gui_hover
local function on_rates_flow_hovered(e)
  local self = storage.gui[e.player_index]
  if not self or not self.elems.rcalc_window.valid then
    return
  end

  local elem = e.element
  local path = elem.name
  local data = self.display_data_lookup[path]
  if not data then
    return
  end

  local category = data.category
  local output = data.output
  local input = data.input
  local is_watts = data.is_watts
  local suffix = is_watts and { "si-unit-symbol-watt" } or { "gui.rcalc-timescale-suffix-" .. self.selected_timescale }
  --- @type Rate
  local category_rate = category == "ingredients" and input or output

  --- @type GenericPrototype
  local prototype = prototypes[data.type][data.name]

  local name = prototype.localised_name
  local temperature_caption
  if data.temperature then
    temperature_caption = format_number(data.temperature, false, false)
  elseif data.minimum_temperature and data.maximum_temperature then
    temperature_caption = format_number(data.minimum_temperature, false, false)
      .. "–" .. format_number(data.maximum_temperature, false, false)
  elseif data.minimum_temperature then
    temperature_caption = "≥" .. format_number(data.minimum_temperature, false, false)
  elseif data.maximum_temperature then
    temperature_caption = "≤" .. format_number(data.maximum_temperature, false, false)
  end
  if temperature_caption then
    name = { "", name, " (", temperature_caption, { "si-unit-degree-celsius" }, ")" }
  end
  if data.quality and data.quality ~= "normal" then
    name = {
      "",
      name,
      " (",
      prototypes.quality[data.quality].localised_name,
      ")",
    }
  end

  -- Use the multiplier of the displayed snapshot, not an edited text field.
  -- Old saved rows already contain the multiplied counts.
  local count_multiplier = data.machine_count_multiplier or 1
  local machine_counts_caption = build_machine_icons(category_rate.machine_counts, count_multiplier)

  --- @type LocalisedString
  local intermediate_breakdown_caption = { "" }
  local rate_caption
  if category == "intermediates" then
    machine_counts_caption = machine_counts_caption .. "→  " .. build_machine_icons(input.machine_counts, count_multiplier)

    local net_rate = output.rate - input.rate
    rate_caption = {
      "gui.rcalc-colored-caption",
      {
        "",
        {
          "gui.rcalc-tooltip-entry",
          { "gui.rcalc-net-rate" },
          { "", format_number(net_rate, false, true), suffix },
        },
        {
          "gui.rcalc-parenthesized-caption",
          {
            "gui.rcalc-caption-with-suffix",
            format_number(net_rate / (output.rate / output.machines), false, true),
            { "gui.rcalc-machines" },
          },
        },
      },
      get_net_color(net_rate),
    }

    intermediate_breakdown_caption = {
      "",
      "\n\n",
      build_rate_tooltip(output, colors.green, { "gui.rcalc-production" }, suffix),
      "\n",
      build_rate_tooltip(input, colors.red, { "gui.rcalc-consumption" }, suffix),
    }
  else
    rate_caption = build_rate_tooltip(category_rate, colors.white, { "gui.rcalc-rate" }, suffix)
  end

  machine_counts_caption = machine_counts_caption .. "\n"

  elem.tooltip = {
    "",
    { "gui.rcalc-tooltip-title", name },
    machine_counts_caption,
    rate_caption,
    intermediate_breakdown_caption,
    recipe_book_available()
        and { "", "\n\n", { "gui.rcalc-open-in-recipe-book-instruction", { "mod-name.RecipeBook" } } }
      or nil,
  }
end

--- @param e EventData.on_gui_leave
local function on_rates_flow_left(e)
  e.element.tooltip = ""
end

flib_gui.add_handlers({
  on_completion_checkbox_checked = on_completion_checkbox_checked,
  on_rates_flow_clicked = on_rates_flow_clicked,
  on_rates_flow_hovered = on_rates_flow_hovered,
  on_rates_flow_left = on_rates_flow_left,
})

--- @param parent LuaGuiElement
--- @param category DisplayCategory
--- @param rates RatesDisplayData[]
--- @param show_machines boolean
--- @param show_checkboxes boolean
--- @param show_breakdown boolean
local function build_rates_table(parent, category, rates, show_machines, show_checkboxes, show_breakdown)
  --- @type flib.GuiElemDef
  local rates_table = { type = "table", style = "slot_table", column_count = 1 }

  for _, data in pairs(rates) do
    local output = data.output
    local input = data.input
    local category_rate = data.category == "ingredients" and input or output
    local raw_rate = category_rate.rate

    local rate_color = colors.white
    if category == "intermediates" then
      raw_rate = flib_math.round(output.rate - input.rate, 0.00001) -- Floating point sucks
      rate_color = get_net_color(raw_rate)
    end

    local rate_caption = format_number(raw_rate, data.is_watts, category == "intermediates")

    local flow = {
      type = "flow",
      name = data.path,
      style = "rcalc_rates_table_row_flow",
      raise_hover_events = true,
      game_controller_interaction = defines.game_controller_interaction and defines.game_controller_interaction.always,
      handler = {
        [defines.events.on_gui_click] = on_rates_flow_clicked,
        [defines.events.on_gui_hover] = on_rates_flow_hovered,
        [defines.events.on_gui_leave] = on_rates_flow_left,
      },
    }

    if show_checkboxes then
      flow[#flow + 1] = {
        type = "checkbox",
        name = data.path,
        state = data.completed,
        handler = {
          [defines.events.on_gui_checked_state_changed] = on_completion_checkbox_checked,
        },
      }
    end

    local button_style = "rcalc_transparent_slot"
    if data.path == "item/rcalc-heat-dummy/normal" then
      button_style = "rcalc_transparent_slot_no_shadow"
    end

    if data.type == "item" then
      flow[#flow + 1] = {
        type = "choose-elem-button",
        name = "icon",
        style = button_style,
        elem_type = "item-with-quality",
        -- XXX: Setting the default value doesn't work nor does it support quality
        elem_mods = { elem_value = { name = data.name, quality = data.quality } },
        ignored_by_interaction = true,
      }
    else
      flow[#flow + 1] = {
        type = "sprite-button",
        name = "icon",
        style = button_style,
        sprite = "fluid/" .. data.name,
        number = data.temperature,
        ignored_by_interaction = true,
      }
    end

    if show_machines then
      local machines_caption = {
        "gui.rcalc-machines-caption",
        build_machine_icons(category_rate.machine_counts),
        format_number(category_rate.machines, false, false),
      }
      if category == "intermediates" then
        local net_machines = raw_rate / (output.rate / output.machines)
        machines_caption = {
          "gui.rcalc-net-machines-caption",
          machines_caption,
          rate_color,
          format_number(net_machines, false, true),
        }
      end
      flow[#flow + 1] = {
        type = "label",
        style = "rcalc_machines_label",
        caption = machines_caption,
        ignored_by_interaction = true,
      }
      flow[#flow + 1] = { type = "empty-widget", style = "flib_horizontal_pusher", ignored_by_interaction = true }
    end

    if category == "intermediates" and show_breakdown then
      flow[#flow + 1] = {
        type = "label",
        style = "rcalc_intermediate_breakdown_label",
        caption = {
          "",
          { "gui.rcalc-colored-caption", format_number(output.rate, data.is_watts, false), colors.green },
          " - ",
          { "gui.rcalc-colored-caption", format_number(input.rate, data.is_watts, false), colors.red },
        },
        ignored_by_interaction = true,
      }
    end

    flow[#flow + 1] = {
      type = "label",
      style = "rcalc_rate_label",
      caption = {
        "gui.rcalc-colored-caption",
        { "", rate_caption, data.is_watts and { "si-unit-symbol-watt" } or "" },
        rate_color,
      },
      ignored_by_interaction = true,
    }
    rates_table[#rates_table + 1] = flow
  end

  flib_gui.add(parent, {
    type = "flow",
    direction = "vertical",
    { type = "label", style = "caption_label", caption = { "gui.rcalc-" .. category } },
    rates_table,
  })
end

local gui_rates = {}

--- @param self GuiData
--- @param set CalculationSet
--- @return CategoryDisplayData
function gui_rates.update_display_data(self, set)
  local timescale_data = gui_util.timescale_data[self.selected_timescale]
  local manual_multiplier = self.manual_multiplier
  local multiplier = timescale_data.multiplier or 1
  local divisor, type_filter, divide_stacks, inserter_stack_size = gui_util.get_divisor(self)
  local show_power_input = self.player.mod_settings["rcalc-show-power-consumption"].value --[[@as boolean]]
  local show_pollution = self.player.mod_settings["rcalc-show-pollution"].value --[[@as boolean]]
  local search_query = self.search_query

  local function scale_rate(rate, factor)
    return {
      machine_counts = rate.machine_counts,
      machines = rate.machines * manual_multiplier,
      rate = rate.rate * factor,
    }
  end

  --- @type table<DisplayCategory, RatesDisplayData[]>
  local category_display_data = {
    products = {},
    intermediates = {},
    ingredients = {},
  }
  --- @type DisplayDataLookup
  local display_data_lookup = {}

  if (timescale_data.divisor_required or type_filter) and (not divisor or divisor <= 0) then
    self.display_data_lookup = display_data_lookup
    return category_display_data
  end
  -- A single update can contain several qualities or temperatures of the
  -- same material. Cache matches only for this player, query and refresh.
  local dictionary, matches
  if search_query ~= "" then
    dictionary = flib_dictionary.get(self.player.index, "search") or {}
    matches = {}
  end
  local base_factor = multiplier * manual_multiplier / (divisor or 1)
  -- Contributions are immutable between selection edits. Match fluid temperatures only
  -- once per aggregate, not on every keystroke, unit change or history navigation.
  if set.contributors and not set.temperatures_matched then
    set.rates = fluid_rates.match(set.rates)
    set.temperatures_matched = true
  end
  for path, rates in pairs(set.rates) do
    local is_power = path == "item/rcalc-power-dummy/normal"
    local is_watts = is_power or path == "item/rcalc-heat-dummy/normal"
    local is_pollution = path == "item/rcalc-pollution-dummy/normal"
    if type_filter and (type_filter ~= rates.type or is_watts or is_pollution) then goto continue end
    if is_pollution and not show_pollution then goto continue end
    if is_power and not show_power_input and rates.output.rate <= 0 then goto continue end
    if matches then
      local text = dictionary[rates.type .. "/" .. rates.name] or rates.name
      local match = matches[text]
      if match == nil then
        match = string.find(helpers.multilingual_to_lower(text), search_query, 1, true) ~= nil
        matches[text] = match
      end
      if not match then goto continue end
    end

    local factor = is_watts and manual_multiplier or base_factor
    if divide_stacks or inserter_stack_size then
      local stack_size = prototypes.item[rates.name].stack_size
      factor = factor / (inserter_stack_size and math.min(stack_size, inserter_stack_size) or stack_size)
    end
    local output = scale_rate(rates.output, factor)
    local input = scale_rate(rates.input, factor)

    --- @type DisplayCategory
    local category = "products"
    local sorting_rate = output.rate
    if output.rate > 0 and input.rate > 0 then
      category = "intermediates"
      sorting_rate = output.rate - input.rate
    elseif input.rate > 0 then
      category = "ingredients"
      sorting_rate = input.rate
    end

    if is_power and not show_power_input then
      category, sorting_rate = "products", output.rate
    end

    --- @type RatesDisplayData
    local data = {
      type = rates.type,
      name = rates.name,
      quality = rates.quality,
      temperature = rates.temperature,
      minimum_temperature = rates.minimum_temperature,
      maximum_temperature = rates.maximum_temperature,
      output = output,
      input = input,
      path = path,
      category = category,
      sorting_rate = sorting_rate,
      completed = set.completed[path] or false,
      is_watts = is_watts,
      machine_count_multiplier = manual_multiplier ~= 1 and manual_multiplier or nil,
    }
    local category_data = category_display_data[category]
    category_data[#category_data + 1] = data
    display_data_lookup[path] = data

    ::continue::
  end

  for _, rates in pairs(category_display_data) do
    table.sort(rates, function(a, b)
      if a.sorting_rate == b.sorting_rate then return a.path < b.path end
      return a.sorting_rate > b.sorting_rate
    end)
  end

  self.display_data_lookup = display_data_lookup

  return category_display_data
end

--- @param self GuiData
--- @param category_display_data CategoryDisplayData
--- @param show_checkboxes boolean
--- @param show_intermediate_breakdowns boolean
function gui_rates.update_gui(self, category_display_data, show_checkboxes, show_intermediate_breakdowns)
  local has_ingredients = #category_display_data.ingredients > 0
  local has_intermediates = #category_display_data.intermediates > 0
  local has_products = #category_display_data.products > 0

  local rates_flow = self.elems.rates_flow
  rates_flow.clear()

  if has_ingredients then
    build_rates_table(
      rates_flow,
      "ingredients",
      category_display_data.ingredients,
      not has_intermediates and not has_products,
      show_checkboxes,
      show_intermediate_breakdowns
    )
    if has_intermediates or has_products then
      rates_flow.add({ type = "line", direction = "vertical" })
    end
  end
  if has_intermediates or has_products then
    rates_flow = rates_flow.add({ type = "flow", style = "rcalc_rates_table_vertical_flow", direction = "vertical" })
  end

  if has_products then
    build_rates_table(
      rates_flow,
      "products",
      category_display_data.products,
      true,
      show_checkboxes,
      show_intermediate_breakdowns
    )
    if has_intermediates then
      rates_flow.add({ type = "line", direction = "horizontal" })
    end
  end

  if has_intermediates then
    build_rates_table(
      rates_flow,
      "intermediates",
      category_display_data.intermediates,
      true,
      show_checkboxes,
      show_intermediate_breakdowns
    )
  end

  if not has_ingredients and not has_intermediates and not has_products then
    rates_flow.add({ type = "label", style = "rcalc_machines_label", caption = { "gui.rcalc-no-rates-to-display" } })
  end
end

return gui_rates
