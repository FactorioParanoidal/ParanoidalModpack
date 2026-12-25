local sites = require('sites')
local path = require('construction-path')
local records = require('site-copies')
local format_number = require('util').format_number
local frame_name = 'rsc_material_cost'

local function selected_variant(player)
    local entity = player and player.selected
    if entity and entity.valid then
        local name = entity.type == 'entity-ghost' and entity.ghost_name or entity.name
        return sites.lookup(name) or sites.for_final(name)
    end
    return sites.main
end

-- Only count the input actually held by this machine, at the recipe quality.
-- A running craft has already removed its ingredients from those inventories.
local function balance(entity, work, finished, expected)
    local recipe, quality = entity.get_recipe()
    if not recipe or recipe.name ~= expected then return end
    local cycles = math.max(0, work - finished - (entity.is_crafting() and 1 or 0))
    local input = entity.get_inventory(defines.inventory.crafter_input)
    return function(ingredient)
        local held = 0
        if ingredient.type == 'fluid' then held = entity.get_fluid_count(ingredient.name)
        elseif input then held = input.get_item_count{name = ingredient.name, quality = quality} end
        return math.max(0, math.ceil(ingredient.amount * cycles - held))
    end
end

-- The original command and RCON always quote a fresh build. The Nuclear
-- shortcut opts into a snapshot of one real site, or a fresh ghost's plan.
local function report(player, site, row)
    local variant = site and sites.helion or selected_variant(player)
    local surface = site and site.surface or player and player.surface
    local final = prototypes.entity[variant.final]
    if not final or not prototypes.entity[variant.machines[1]] or not prototypes.recipe[variant.recipe] then
        -- A disabled cargo/probe variant is not a request for a normal silo.
        return {{label = {'rsc-cost.disabled', final and final.localised_name or variant.final}}}
    end
    local rows, totals, order = {}, {}, {}
    local function add_material(kind, name, amount)
        local icon = player and ('[img=' .. kind .. '/' .. name .. '] ') or ''
        rows[#rows + 1] = {amount = player and format_number(amount) or tostring(amount),
            label = {'', icon, prototypes[kind][name].localised_name}}
    end
    local function heading(label) rows[#rows + 1] = {label = label} end
    heading({row and 'rsc-cost.delivery' or 'rsc-cost.building', final.localised_name})
    if surface then heading({'rsc-cost.surface', surface.name}) end
    if site and not row then
        heading({'rsc-cost.kit'})
        add_material('item', variant.kit, 1)
    end
    local stage = row and row.stage or path.next_stage(surface, 1, variant)
    while stage <= 6 do
        local current = row and stage == row.stage
        local recipe = prototypes.recipe[variant.recipes[stage]]
        local work = current and row.work_value or path.work(stage, variant)
        if not recipe or not prototypes.entity[variant.machines[stage]] or not work or work <= 0 then
            return {{label = {'rsc-cost.unavailable', stage}}}
        end
        local ingredients, needed = recipe.ingredients
        if current then
            local done = math.min(work, site.products_finished)
            needed = balance(site, work, done, variant.recipes[stage])
            if not needed then return {{label = {'rsc-cost.unavailable', stage}}} end
            local progress = math.min(100, math.floor(100 * (done + site.crafting_progress) / work))
            heading({'rsc-cost.progress', stage, format_number(done), format_number(work), progress})
            local output = site.get_output_inventory()
            if output and not output.is_empty() then heading({'rsc-status.empty-output'})
            elseif row.stalled then heading({type(row.stalled) == 'string' and row.stalled or 'rsc-status.waiting'}) end
        else
            heading({'rsc-cost.stage-work', stage, player and format_number(work) or tostring(work)})
        end
        local before = #rows
        for _, ingredient in ipairs(ingredients) do
            local kind, name = ingredient.type, ingredient.name
            local amount = needed and needed(ingredient) or ingredient.amount * work
            if amount > 0 then
                add_material(kind, name, amount)
                local key = kind .. '/' .. name
                if not totals[key] then order[#order + 1] = {kind, name, key} end
                totals[key] = (totals[key] or 0) + amount
            end
        end
        if #rows == before then
            rows[#rows + 1] = {label = {#ingredients == 0 and 'rsc-cost.no-input' or 'rsc-cost.stocked'}, amount = '—'}
        end
        stage = path.next_stage(surface, stage + 1, variant)
    end
    if row and #order == 0 then heading({'rsc-cost.supplied'})
    else heading({row and 'rsc-cost.remaining' or 'rsc-cost.total'}) end
    for _, item in ipairs(order) do add_material(item[1], item[2], totals[item[3]]) end
    return rows
end

local function adjust(player, frame)
    local width = math.max(260, math.min(540, math.floor(player.display_resolution.width / player.display_scale) - 80))
    local height = math.max(130, math.min(560, math.floor(player.display_resolution.height / player.display_scale) - 150))
    local pane = frame.body.list
    pane.style.width, pane.style.maximal_height = width, height
    for _, label in pairs(pane.rows.children) do
        if label.type == 'label' and label.tags.material then label.style.maximal_width = width - 146 end
    end
    frame.title.caption_text.style.maximal_width = width - 52
end

local function show(player, rows)
    local screen = player.gui.screen
    local old = screen[frame_name]
    local location = old and old.location
    if old then old.destroy() end
    local legacy = player.gui.center.tc_frame_message_board
    if legacy and legacy.get_mod() == script.mod_name then legacy.destroy() end
    local frame = screen.add{type = 'frame', name = frame_name, direction = 'vertical'}
    local title = frame.add{type = 'flow', name = 'title', direction = 'horizontal'}
    title.drag_target = frame
    local caption = title.add{type = 'label', name = 'caption_text', style = 'frame_title', caption = {'rsc-cost.title'}}
    caption.ignored_by_interaction = true
    local drag = title.add{type = 'empty-widget', style = 'draggable_space_header'}
    drag.style.horizontally_stretchable, drag.style.height = true, 24
    drag.drag_target = frame
    title.add{type = 'sprite-button', name = 'rsc_cost_close', style = 'frame_action_button',
        sprite = 'utility/close', tooltip = {'close'}}
    local body = frame.add{type = 'frame', name = 'body', style = 'inside_shallow_frame_with_padding'}
    local pane = body.add{type = 'scroll-pane', name = 'list', horizontal_scroll_policy = 'never', vertical_scroll_policy = 'auto'}
    local table_element = pane.add{type = 'table', name = 'rows', column_count = 2}
    table_element.style.column_alignments[2] = 'right'
    table_element.style.horizontal_spacing = 12
    for _, row in ipairs(rows) do
        local label = table_element.add{type = 'label', caption = row.label, tags = {material = true}}
        label.style.single_line = false
        if not row.amount then label.style.font = 'default-bold' end
        table_element.add{type = 'label', caption = row.amount or ''}
    end
    adjust(player, frame)
    if location then frame.location = location else frame.force_auto_center() end
    player.opened = frame
end

local function open_helion_site(index)
    local player = game.get_player(index)
    if not (player and player.valid) then return false end
    local entity = player.selected
    if not entity and player.opened_gui_type == defines.gui_type.entity then entity = player.opened end
    if not (entity and entity.valid and entity.force == player.force) then return false end
    local ghost = entity.type == 'entity-ghost'
    local name = ghost and entity.ghost_name or entity.name
    if sites.lookup(name) ~= sites.helion and not (ghost and name == sites.helion.final) then return false end
    local row = not ghost and records.record(entity)
    if not ghost and (not row or row.entry or row.unpaid or row.transfer or row.busy) then
        local reason = row and (row.transfer and 'rsc-copy.reserved' or row.unpaid and 'rsc-copy.pending')
        player.print({reason or 'rsc-status.waiting'})
    else
        show(player, report(player, entity, row))
    end
    return true
end

commands.add_command('rsc-totalcost', {'rsc-cost.help'}, function(event)
    local player = event.player_index and game.get_player(event.player_index)
    if event.player_index and not player then return end
    local rows = report(player)
    if player then
        if player.valid then show(player, rows) end
        return
    end
    for _, row in ipairs(rows) do
        local line = row.amount and {'', row.amount, ' ', row.label} or row.label
        localised_print(line)
        rcon.print(line)
    end
end)

script.on_event(defines.events.on_gui_click, function(event)
    local button = event.element
    if not (button and button.valid) then return end
    local player = game.get_player(event.player_index)
    if not player then return end
    if button.name == 'rsc_cost_close' then
        local frame = player.gui.screen[frame_name]
        if frame and button.parent == frame.title then frame.destroy() end
    elseif button.name == 'bt_destroy_my_parent' and button.parent and button.parent == player.gui.center.tc_frame_message_board
        and button.parent.get_mod() == script.mod_name then
        button.parent.destroy()
    end
end)

script.on_event(defines.events.on_gui_closed, function(event)
    local frame = event.element
    if not (frame and frame.valid and frame.name == frame_name) then return end
    local player = game.get_player(event.player_index)
    if player and player.gui.screen[frame_name] == frame then frame.destroy() end
end)

script.on_event({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed}, function(event)
    local player = game.get_player(event.player_index)
    local frame = player.gui.screen[frame_name]
    if frame then adjust(player, frame); frame.force_auto_center() end
end)

return {open_helion_site = open_helion_site}
