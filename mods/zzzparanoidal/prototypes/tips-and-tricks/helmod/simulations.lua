-- Each init chunk is a self-contained world. Nothing runs in the player's factory.
-- Real assembler/belt animation; labelled planning numbers and schematic arrows, not a throughput test.
local prelude = [=[
local sim = game.simulation
local surface = game.surfaces[1]
local force = game.forces.player
-- Deliberately use standard quality, no modules and no research bonuses in the numeric examples.
local quality = prototypes.quality.normal
local C = {
    in_ = {1, 0.77, 0.38}, link = {0.42, 0.8, 1}, out = {0.52, 1, 0.64},
    warn = {1, 0.47, 0.42}, white = {0.95, 0.96, 1}, dim = {0.65, 0.71, 0.78},
    edge = {0.28, 0.34, 0.4, 0.95}, bg = {0.03, 0.05, 0.075, 0.93},
}
local function L(key, ...) return {"zzz-helmod-sim." .. key, ...} end
local function N(n) return (string.format("%.2f", n):gsub("%.?0+$", "")) end
local function item(name) return "item/" .. name end
local function icon(name) return "helmod-" .. name .. "_white" end
local function text(x, y, caption, color, scale, align)
    return rendering.draw_text{
        surface = surface, target = {x, y}, text = caption, use_rich_text = true,
        font = "default-bold", scale = scale or 1.1, color = color or C.white,
        alignment = align or "center", vertical_alignment = "middle", draw_on_ground = false,
    }
end
local function rect(x, y, w, h, color, outline)
    return rendering.draw_rectangle{surface = surface, left_top = {x, y}, right_bottom = {x + w, y + h},
        color = color, filled = not outline, width = 2, draw_on_ground = true}
end
local function line(x, y, u, v, color)
    return rendering.draw_line{surface = surface, from = {x, y}, to = {u, v}, color = color, width = 3,
        draw_on_ground = true}
end
local function sprite(path, x, y, scale)
    return rendering.draw_sprite{sprite = path, surface = surface, target = {x, y}, x_scale = scale or 0.78,
        y_scale = scale or 0.78, render_layer = "light-effect"}
end
local function card(x, y, w, title, caption, path, color)
    color = color or C.link
    rect(x - w/2, y - 1.03, w, 2.06, C.bg)
    local border = rect(x - w/2, y - 1.03, w, 2.06, C.edge, true)
    local shift = path and 0.60 or 0
    if path then sprite(path, x - w/2 + 0.93, y, 0.75) end
    local heading = text(x + shift, y - 0.49, title, C.dim, 0.95)
    local value = text(x + shift, y + 0.40, caption, color, 1.12)
    return {border = border, heading = heading, value = value}
end
local function chips(rows, y)
    local cards = {}
    local w = 24/#rows
    for i, row in ipairs(rows) do
        cards[i] = card((i - (#rows + 1)/2)*w, y, w - 0.44, L(row[1]), L(row[2]), row[3], row[4])
    end
    return function(selected)
        for i, c in ipairs(cards) do c.border.color = i == selected and C.in_ or C.edge end
    end
end
local function arrow(x, y, u, v, color, path)
    local dx, dy = u - x, v - y
    local len = math.sqrt(dx*dx + dy*dy)
    local a, b = dx/len, dy/len
    local body = line(x, y, u, v, color)
    local head1 = line(u, v, u - 0.57*a + 0.35*b, v - 0.57*b - 0.35*a, color)
    local head2 = line(u, v, u - 0.57*a - 0.35*b, v - 0.57*b + 0.35*a, color)
    local dot = sprite(path, x, y, 0.46)
    return function(t, moving, tone)
        local f = (t % 106)/106
        body.color, head1.color, head2.color = tone or color, tone or color, tone or color
        dot.visible = moving
        if moving then dot.target = {x + f*dx, y + f*dy} end
    end
end
local function canvas(title)
    surface.always_day = true
    surface.build_checkerboard{{-20, -14}, {20, 14}}
    sim.camera_position = {0, 0}
    sim.camera_zoom = 0.83
    sim.camera_alt_info = false
    sim.hide_cursor = true
    rect(-13, -6.48, 26, 1.3, C.bg)
    rect(-13, -6.48, 0.16, 1.3, C.in_)
    text(-12.4, -5.83, L(title), C.white, 1.38, "left")
    local badge = text(12.4, -5.83, "", C.in_, 1.08, "right")
    rect(-13, 5.26, 26, 1.18, C.bg)
    local hint = text(0, 5.84, "", C.white, 1.12)
    return function(step, max, caption)
        badge.text = string.format("%02d / %02d", step, max)
        hint.text = caption
    end
end
local function make(name, x, y, direction)
    return assert(surface.create_entity{name = name, position = {x, y}, force = force,
        direction = direction, quality = quality, create_build_effect_smoke = false}, name)
end
local function amount(entries, name)
    local count = 0
    for _, e in ipairs(entries) do
        if e.name == name then
            assert(not e.probability or e.probability == 1, "non-fixed demonstration yield: " .. name)
            count = count + assert(e.amount, "missing demonstration amount: " .. name)
        end
    end
    assert(count > 0, "missing demonstration material: " .. name)
    return count
end
local function craft(name, machine)
    local recipe = assert(prototypes.recipe[name], name)
    local host = assert(prototypes.entity[machine], machine)
    local craft_rate = host.get_crafting_speed(quality)/recipe.energy
    local yield = amount(recipe.products, name)
    return {recipe = recipe, machine = machine, result = yield, rate = craft_rate*yield}
end
local gear_name, science_name = "iron-gear-wheel", "automation-science-pack"
local assembler1, assembler2 = "assembling-machine-1", "assembling-machine-2"
local science_target = 8 -- packs per minute, a learner's goal, not a fixed recipe value
local function supply()
    make("substation", 0, 7.5)
    make("electric-energy-interface", 0, 10)
end
local function worker(plan, x, y)
    local name = plan.recipe.name
    force.recipes[name].enabled = true
    local entity = make(plan.machine, x, y)
    entity.set_recipe(name, quality)
    local configured = entity.get_recipe()
    assert(configured and configured.name == name, "cannot set recipe: " .. name)
    local input = assert(entity.get_inventory(defines.inventory.crafter_input))
    local output = assert(entity.get_output_inventory())
    local function step()
        for _, ingredient in ipairs(plan.recipe.ingredients) do
            if ingredient.type == "item" and input.get_item_count{name = ingredient.name, quality = quality} < ingredient.amount then
                input.insert{name = ingredient.name, count = ingredient.amount, quality = quality}
            end
        end
        output.clear()
    end
    step()
    return {entity = entity, feed = step}
end
local function timeline(title, count, duration, build)
    local tick = 0
    local status, animate
    local function failure(err)
        script.on_nth_tick(1, nil)
        log("Helmod tips [" .. title .. "]: " .. tostring(err))
        text(0, 0, L("error"), C.warn, 1.25)
    end
    local function run()
        if tick == 0 then status = canvas(title); animate = build() end
        local phase = math.floor(tick/duration) % count + 1
        animate(tick, phase, status)
        tick = tick + 1
    end
    -- Some engine initialisation happens after the simulation's init code.
    script.on_nth_tick(1, function()
        local ok, err = pcall(run)
        if not ok then failure(err) end
    end)
end
]=]

local simulations = {}
local function lesson(name, phases, ticks, body)
    simulations[name] = {init = prelude .. string.format("\ntimeline(%q, %d, %d, function()\n", name, phases, ticks) .. body .. "\nend)\n"}
end

lesson("first", 4, 205, [=[
    local plan = craft(science_name, assembler1)
    local needed = science_target/(plan.rate*60)
    local placed = math.ceil(needed - 1e-9)
    local highlight = chips({
        {"first-line-a", "first-line-b", icon("add_table")}, {"first-recipe-a", "first-recipe-b", icon("script")},
        {"first-clock-a", "first-clock-b", icon("process")}, {"first-goal-a", "first-goal-b", item(science_name), C.out},
    }, -3.55)
    supply()
    local actors = {}
    for i = 1, math.min(placed, 5) do
        actors[i] = worker(plan, (i - (math.min(placed, 5) + 1)/2)*3.65, 0)
        actors[i].entity.disabled_by_script = true
    end
    local rate = card(-8, 3.42, 7.55, L("first-one"), L("per-min", N(plan.rate*60)), item(science_name), C.out)
    local count = card(0, 3.42, 7.55, L("first-model"), "—", item(assembler1), C.link)
    local build = card(8, 3.42, 7.55, L("first-build"), "—", item(assembler1), C.out)
    local previous
    return function(t, phase, status)
        if phase ~= previous then
            highlight(phase)
            rate.border.color = phase == 4 and C.out or C.edge
            count.value.text = phase == 4 and N(needed) or "—"
            build.value.text = phase == 4 and tostring(placed) or "—"
            build.border.color = phase == 4 and C.out or C.edge
            status(phase, 4, phase == 4 and L("first-step4", N(science_target)) or L("first-step" .. phase))
            for _, actor in ipairs(actors) do actor.entity.disabled_by_script = phase ~= 4 end
            previous = phase
        end
        if t % 20 == 0 then for _, actor in ipairs(actors) do actor.feed() end end
    end
]=])

lesson("chain", 3, 245, [=[
    local science = craft(science_name, assembler1)
    local gears = craft(gear_name, assembler1)
    local gear_cost = amount(science.recipe.ingredients, gear_name)/science.result
    local needed = science_target*gear_cost
    local per_gear = gears.rate*60
    local gear_count = needed/per_gear
    local supplier_count = math.ceil(gear_count - 1e-9)
    local plates = needed*amount(gears.recipe.ingredients, "iron-plate")/gears.result
    supply()
    local gear = worker(gears, -4.4, 0)
    local extra
    local consumer = worker(science, 4.4, 0.5)
    local link1 = arrow(-10.2, 0, -6.2, 0, C.in_, item("iron-plate"))
    local link2 = arrow(-2.6, 0, 2.6, 0.5, C.link, item(gear_name))
    local extra_link = arrow(-2.6, 3.64, 2.6, 0.88, C.link, item(gear_name))
    local extra_mark = text(-4.4, 2.05, "", C.link, 0.98)
    local extra_shown = supplier_count > 1
    local link3 = arrow(6.2, 0.5, 10.2, 0.5, C.out, item(science_name))
    local input = card(-8, -3.1, 7.55, L("outside"), "", nil, C.in_)
    local middle = card(0, -3.1, 7.55, L("chain-inside"), "", item(gear_name))
    local result = card(8, -3.1, 7.55, L("first-goal-a"), L("per-min", N(science_target)), item(science_name), C.out)
    local built = card(7.7, 3.72, 10.1, L("chain-gear-machines"), "", item(assembler1))
    local previous
    return function(t, phase, status)
        if phase ~= previous then
            gear.entity.disabled_by_script = phase == 1
            consumer.entity.disabled_by_script = phase == 1
            if extra_shown and phase == 3 then
                extra = worker(gears, -4.4, 3.40)
                extra_mark.text = supplier_count > 2 and ("× " .. (supplier_count - 1)) or ""
            elseif extra then
                extra.entity.destroy()
                extra = nil
                extra_mark.text = ""
            end
            input.heading.text = L(phase == 1 and "outside" or "chain-outside")
            input.value.text = {"", phase == 1 and "[item=iron-gear-wheel] " or "[item=iron-plate] ",
                L("per-min", N(phase == 1 and needed or plates))}
            middle.heading.text = L(phase == 1 and "search-ex-gear" or "chain-inside")
            middle.value.text = phase == 2 and L("chain-gap", N(per_gear), N(needed)) or L("per-min", N(needed))
            middle.border.color = phase == 2 and C.warn or C.link
            result.value.text = L("per-min", N(phase == 2 and math.min(science_target, per_gear/gear_cost) or science_target))
            result.border.color = phase == 2 and C.warn or C.out
            built.value.text = phase == 1 and L("chain-bought") or phase == 2 and L("chain-more", N(gear_count)) or L("chain-ready", supplier_count)
            status(phase, 3, L("chain-step" .. phase))
            previous = phase
        end
        if t % 2 == 0 then
            link1(t, phase >= 2, phase == 1 and C.edge or C.in_)
            link2(t, true, phase == 1 and C.in_ or phase == 2 and C.warn or C.link)
            link3(t, true, phase == 2 and C.warn or C.out)
            extra_link(t + 48, extra ~= nil, extra and C.link or C.edge)
        end
        if t % 20 == 0 then
            gear.feed(); consumer.feed()
            if extra then extra.feed() end
        end
    end
]=])

lesson("belts", 3, 250, [=[
    local yellow, red = "transport-belt", "fast-transport-belt"
    -- Unstacked items: four items per tile per lane, two lanes, 60 ticks per second.
    local function capacity(name) return assert(prototypes.entity[name], name).belt_speed*480 end
    local y_rate, r_rate = capacity(yellow), capacity(red)
    local function belt_row(name, y)
        local segments = {}
        for x = -7.5, 7.5 do segments[#segments + 1] = make(name, x, y, defines.direction.east) end
        local first, last = segments[1], segments[#segments]
        local enter, leave = {}, {}
        for i = 1, 2 do enter[i], leave[i] = first.get_transport_line(i), last.get_transport_line(i) end
        local previous_lanes = 0
        return function(lanes)
            -- On replay, the half-belt step must not show leftover items on the other lane.
            if lanes < previous_lanes then
                for _, belt in ipairs(segments) do
                    for i = lanes + 1, previous_lanes do belt.get_transport_line(i).clear() end
                end
            end
            previous_lanes = lanes
            for i = 1, 2 do
                leave[i].clear()
                if i <= lanes and enter[i].can_insert_at_back() then
                    enter[i].insert_at_back({name = gear_name, count = 1, quality = quality}, 1)
                end
            end
        end
    end
    local flow_y = belt_row(yellow, -2.5)
    local flow_r = belt_row(red, 0.5)
    local yellow_label = text(0, -3.75, "", C.in_, 1.19)
    local red_label = text(0, -0.75, "", C.warn, 1.19)
    local result = card(-7, 3.57, 11.6, L("belts-gear"), L("per-sec", N(y_rate)), item(gear_name), C.out)
    local feed = card(6, 3.57, 12.6, L("belts-plate"), "—", item("iron-plate"), C.in_)
    local plan = craft(gear_name, assembler1)
    local iron = y_rate*amount(plan.recipe.ingredients, "iron-plate")/plan.result
    local previous
    return function(_, phase, status)
        local lanes = phase == 1 and 1 or 2
        flow_y(lanes); flow_r(lanes)
        if phase ~= previous then
            yellow_label.text = L("belts-row", "[item=" .. yellow .. "]", N(y_rate/2*lanes), lanes)
            red_label.text = L("belts-row", "[item=" .. red .. "]", N(r_rate/2*lanes), lanes)
            result.value.text = L("per-sec", N(y_rate/2*lanes))
            feed.value.text = phase == 3 and L("belts-compare", N(iron/y_rate), N(iron/r_rate)) or "—"
            feed.border.color = phase == 3 and C.in_ or C.edge
            status(phase, 3, phase == 3 and L("belts-step3", N(iron)) or L("belts-step" .. phase))
            previous = phase
        end
    end
]=])

lesson("limits", 2, 300, [=[
    local plan = craft(gear_name, assembler1)
    local iron_per_gear = amount(plan.recipe.ingredients, "iron-plate")/plan.result
    local c1 = card(-8.55, 0.5, 6.4, L("outside"), "", item("iron-plate"), C.in_)
    local c2 = card(0, 0.5, 6.4, L("first-model"), "", item(assembler1), C.link)
    local c3 = card(8.55, 0.5, 6.4, L("first-goal-a"), "", item(gear_name), C.out)
    local move = arrow(-5.1, 0.5, -3.45, 0.5, C.in_, item("iron-plate"))
    local leave = arrow(3.43, 0.5, 5.08, 0.5, C.out, item(gear_name))
    local field = card(0, -3.2, 14, L("limits-start"), "", icon("parameter"))
    local previous
    return function(t, phase, status)
        if phase ~= previous then
            local input = phase == 1 and 60 or 2*plan.rate*60*iron_per_gear
            local output = input/iron_per_gear
            c1.value.text = L("per-min", N(input))
            c2.value.text = N(output/(plan.rate*60))
            c3.value.text = L("per-min", N(output))
            field.value.text = L("limits-mode" .. phase)
            c1.border.color = phase == 1 and C.in_ or C.edge
            c2.border.color = phase == 2 and C.in_ or C.edge
            status(phase, 2, L("limits-step" .. phase))
            previous = phase
        end
        if t % 2 == 0 then move(t, true); leave(t, true) end
    end
]=])

lesson("search", 3, 235, [=[
    local select = chips({
        {"search-by-output", "search-ex-gear", item(gear_name)}, {"search-by-input", "search-ex-plate", item("iron-plate")},
        {"search-visibility", "search-unavailable", icon("search"), C.warn},
    }, -2.5)
    local result = card(0, 1.46, 20, L("search-list"), "", icon("script"))
    local previous
    return function(_, phase, status)
        if phase == previous then return end
        select(phase)
        result.value.text = L("search-result" .. phase)
        result.border.color = phase == 3 and C.warn or C.out
        status(phase, 3, L("search-step" .. phase))
        previous = phase
    end
]=])

lesson("machines", 3, 245, [=[
    local a, b = craft(science_name, assembler1), craft(science_name, assembler2)
    supply()
    local left = worker(a, -5.2, -0.5)
    local right = worker(b, 5.2, -0.5)
    local x = card(-6, 2.74, 11, L("machine-tier", 1), L("machine-count", N(science_target/(a.rate*60))), item(assembler1))
    local y = card(6, 2.74, 11, L("machine-tier", 2), L("machine-count", N(science_target/(b.rate*60))), item(assembler2))
    local effect = card(0, -3.52, 17, L("machine-config"), L("machine-standard"), icon("process"), C.out)
    local previous
    return function(t, phase, status)
        if phase ~= previous then
            x.border.color = phase == 1 and C.out or C.edge
            y.border.color = phase == 2 and C.out or C.edge
            effect.border.color = phase == 3 and C.in_ or C.edge
            effect.value.text = phase == 3 and L("machine-effects") or L("machine-standard")
            left.entity.disabled_by_script = phase ~= 1
            right.entity.disabled_by_script = phase < 2
            status(phase, 3, L("machine-step" .. phase))
            previous = phase
        end
        if t % 20 == 0 then left.feed(); right.feed() end
    end
]=])

lesson("blocks", 2, 280, [=[
    card(-7.3, -0.8, 8.4, L("blocks-a"), L("search-ex-gear"), item(gear_name))
    card(7.3, -0.8, 8.4, L("blocks-b"), L("blocks-science"), item(science_name), C.out)
    local link = arrow(-2.92, -0.8, 2.92, -0.8, C.link, item(gear_name))
    local plan = card(0, -3.63, 23.55, L("blocks-line"), "", icon("add_table"))
    local summary = card(0, 2.55, 18, L("blocks-total"), "", icon("list_view"), C.in_)
    local previous
    return function(t, phase, status)
        if phase ~= previous then
            plan.value.text = L("blocks-mode" .. phase)
            summary.value.text = L("blocks-result" .. phase)
            status(phase, 2, L("blocks-step" .. phase))
            previous = phase
        end
        if t % 2 == 0 then link(t, phase == 2, phase == 1 and C.edge or C.link) end
    end
]=])

lesson("fluids", 3, 235, [=[
    local recipe = prototypes.recipe["angels-water-purified"]
    local input, output, side = "water", "angels-water-purified", "angels-water-saline"
    local values, title
    if recipe then
        values = {L("cycle", amount(recipe.ingredients, input)), L("cycle", amount(recipe.products, output)), L("cycle", amount(recipe.products, side))}
        title = recipe.localised_name
    else
        -- Generic flow diagram if Angel's water treatment is not installed.
        output, side = "water", "steam"
        values = {L("outside"), L("fluids-main"), L("fluids-side")}
        title = L("fluids-diagram")
    end
    card(-8.4, 0.25, 6.8, L("outside"), values[1], "fluid/" .. input, C.in_)
    card(0, 0.25, 6.0, L("fluids-recipe"), title, icon("script"))
    card(8.4, -1.65, 6.9, L("fluids-main"), values[2], "fluid/" .. output, C.out)
    local extra = card(8.4, 2.15, 6.9, L("fluids-side"), values[3], "fluid/" .. side, C.link)
    local a = arrow(-4.82, 0.25, -3.18, 0.25, C.in_, "fluid/" .. input)
    local b = arrow(3.15, 0.23, 4.87, -1.39, C.out, "fluid/" .. output)
    local c = arrow(3.15, 0.37, 4.87, 1.93, C.link, "fluid/" .. side)
    rect(5.1, 3.54, 6.55, 0.45, C.bg)
    local bar = rect(5.13, 3.57, 0.1, 0.39, C.link)
    local previous
    return function(t, phase, status)
        if phase ~= previous then
            status(phase, 3, L("fluids-step" .. phase))
            extra.border.color = phase == 2 and C.warn or C.link
            previous = phase
        end
        if t % 2 == 0 then
            a(t, phase ~= 2); b(t + 23, phase ~= 2); c(t + 43, phase ~= 2, phase == 2 and C.warn or C.link)
            local p = (t % 235)/235
            bar.right_bottom = {5.23 + 6.3*(phase == 1 and p or phase == 2 and 1 or math.max(0, 1 - 2*p)), 3.96}
            bar.color = phase == 2 and C.warn or C.link
        end
    end
]=])

lesson("solver", 3, 240, [=[
    local select = chips({
        {"solver-simple", "solver-elements", icon("script")}, {"solver-coupled", "solver-matrix", icon("parameter")},
        {"solver-audit", "solver-numbers", icon("list_view"), C.out},
    }, -2.75)
    local a = card(-8.6, 1.25, 6.3, L("outside"), L("solver-target"), icon("arrow_right"), C.in_)
    local b = card(0, 1.25, 6.3, L("solver-recipes"), L("solver-coupled"), icon("script"))
    local c = card(8.6, 1.25, 6.3, L("blocks-total"), L("solver-numbers"), icon("list_view"), C.out)
    local link = arrow(-5.25, 1.25, -3.35, 1.25, C.in_, icon("arrow_right"))
    local exit = arrow(3.35, 1.25, 5.25, 1.25, C.out, icon("arrow_right"))
    local previous
    return function(t, phase, status)
        if phase ~= previous then
            select(phase); status(phase, 3, L("solver-step" .. phase))
            a.border.color = phase == 1 and C.in_ or C.edge
            b.border.color = phase == 2 and C.link or C.edge
            c.border.color = phase == 3 and C.out or C.edge
            previous = phase
        end
        if t % 2 == 0 then link(t, phase >= 2); exit(t, phase == 3) end
    end
]=])

local function reference(name, rows)
    lesson(name, #rows, 235, string.format([[
        local focus = chips(%s, -1.45)
        local detail = card(0, 2.2, 23, L(%q), "", nil, C.out)
        local last
        return function(_, phase, status)
            if last == phase then return end
            focus(phase)
            detail.value.text = L(%q .. phase)
            status(phase, %d, L(%q .. phase))
            last = phase
        end
    ]], serpent.line(rows, {comment = false}), name .. "-detail", name .. "-example", #rows, name .. "-step"))
end

reference("plans", {
    {"plans-summary", "plans-totals", "helmod-list_view_white"}, {"plans-pin", "plans-on-screen", "helmod-push_pin_white"},
    {"plans-copy", "plans-exchange", "helmod-copy_white"}, {"plans-access", "plans-permissions", "helmod-edit_document_white"},
})
reference("checks", {
    {"checks-time", "first-clock-b", "helmod-process_white"}, {"checks-input", "first-goal-b", "item/iron-gear-wheel"},
    {"checks-machine", "checks-speed", "item/assembling-machine-1"},
})
reference("tools", {
    {"tools-prefs", "tools-defaults", "helmod-settings_white"}, {"tools-special", "tools-sources", "helmod-create_white"},
    {"tools-debug", "tools-diagnose", "helmod-run_test_white"},
})

return simulations
