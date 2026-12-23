-- Professions: right after the landing every new player chooses what they did on board. In single
-- player the game is paused (tick_paused) until the choice. Each profession half-researches a few
-- technologies (saved progress 0.5) and gives its kit; the mechanic also has four defect-control
-- levels researched and doubles the start repair packs; the biologist gets seed recipes and,
-- later, a big bio farm by supply pod. The guards take all the ammo lying in the start wrecks and
-- the ship: in single player at once, in multiplayer shared equally among the guards once every
-- connected player has chosen or a minute after the first guard.
-- Late players (created after config.professions.window) choose too, once, but get only the
-- bonuses: technologies, recipes, RPG levels and the hand mining bonus; no kits, water, wreck ammo,
-- repair packs, survey or bio farm (user decision 2026-11-08).
local config = require("bnl-config")
local util = require("scripts.util")
local journal = require("scripts.journal")
local events = require("scripts.events")
local start = require("scripts.start")
local pods = require("scripts.pods")
local scheduler = require("scripts.scheduler")
local quality = require("scripts.quality")
local geology = require("scripts.geology")
local goals = require("scripts.goals")
local M = {}
local cfg = config.professions

local FRAME = "bnl_profession"

local function state()
    return storage.bnl and storage.bnl.professions
end

function M.init()
    -- late_rules: the map knows late players (older maps get it once in M.migrate)
    storage.bnl.professions = storage.bnl.professions or {late_rules = true}
    local s = storage.bnl.professions
    s.chosen, s.open, s.late = s.chosen or {}, s.open or {}, s.late or {}
end

local function is_late(s, index)
    return s.late ~= nil and s.late[index] == true
end

function M.enabled()
    return state() ~= nil and util.enabled("bnl-start-professions")
end

local function card(parent, key)
    local spec = cfg.list[key]
    local frame = parent.add({type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"})
    frame.style.width = 210
    frame.style.vertically_stretchable = true
    local head = frame.add({type = "flow", direction = "horizontal"})
    head.style.vertical_align = "center"
    local sprite = spec.sprite
    if sprite and not helpers.is_valid_sprite_path(sprite) then sprite = "utility/questionmark" end
    head.add({type = "sprite", sprite = sprite})
    head.add({type = "label", caption = {"bnl-profession." .. key}, style = "caption_label"})
    local text = frame.add({type = "label", caption = {"bnl-profession-description." .. key}})
    text.style.single_line = false
    text.style.width = 190
    local filler = frame.add({type = "empty-widget"})
    filler.style.vertically_stretchable = true
    local button = frame.add({type = "button", caption = {"bnl.profession-pick"}, style = "confirm_button",
        tags = {bnl_profession = key}})
    button.style.horizontally_stretchable = true
end

function M.show(player)
    if not M.enabled() then return end
    local s = state()
    if s.chosen[player.index] then return end
    local screen = player.gui.screen
    if screen[FRAME] then screen[FRAME].destroy() end
    local frame = screen.add({type = "frame", name = FRAME, direction = "vertical", caption = {"bnl.profession-title"}})
    frame.auto_center = true
    local intro = frame.add({type = "label", caption = {"bnl.profession-intro"}})
    intro.style.single_line = false
    intro.style.maximal_width = 1100
    local late = is_late(s, player.index)
    if late then
        local note = frame.add({type = "label", caption = {"bnl.profession-late"}})
        note.style.single_line = false
        note.style.maximal_width = 1100
        note.style.font = "default-bold"
    end
    -- the landing goes on: falling debris (scripts/falling.lua), shown while any is still coming
    local minutes = util.falling_minutes()
    if minutes then
        local warning = frame.add({type = "label", caption = {"bnl.profession-falling", minutes, util.falling_radius()}})
        warning.style.single_line = false
        warning.style.maximal_width = 1100
        warning.style.font = "default-bold"
        warning.style.font_color = {1, 0.55, 0.25}
    end
    local row = frame.add({type = "flow", direction = "horizontal"})
    row.style.horizontal_spacing = 8
    for _, key in ipairs(cfg.order) do card(row, key) end
    s.open[player.index] = true
    if not late and not game.is_multiplayer() and util.enabled("bnl-start-pause") and not game.tick_paused then
        s.paused = true
        game.tick_paused = true
    end
end

local function half(force, name)
    local tech = force.technologies[name]
    if not (tech and tech.enabled and not tech.researched) then return end
    if force.current_research == tech then
        force.research_progress = math.max(force.research_progress, 0.5)
    else
        tech.saved_progress = math.max(tech.saved_progress or 0, 0.5)
    end
end

-- The player's character; during the vanilla crash cutscene (the choice opens at once) it is kept
-- aside as cutscene_character and player.character is nil.
local body = util.body

local function spill(player, stack)
    local character = body(player)
    local surface = character and character.surface or player.physical_surface
    surface.spill_item_stack({position = character and character.position or player.physical_position, stack = stack,
        enable_looted = true, allow_belts = false})
end

-- Inserts into the character's inventory; returns the count inserted.
local function insert(player, stack)
    local character = body(player)
    return character and character.insert(stack) or 0
end

-- entry: {name, count, quality_steps = {min, max}} (one random step up for the whole entry).
local function give(player, items)
    for _, entry in ipairs(items or {}) do
        if util.item_exists(entry[1]) then
            local q = entry.quality_steps and quality.step_up(util.int(entry.quality_steps)) or "normal"
            local inserted = insert(player, {name = entry[1], count = entry[2], quality = q})
            if inserted < entry[2] then
                spill(player, {name = entry[1], count = entry[2] - inserted, quality = q})
            end
        end
    end
end

local function put_armor(player, name)
    local character = body(player)
    local slot = character and character.get_inventory(defines.inventory.character_armor)
    if slot and slot.is_empty() and util.item_exists(name) and prototypes.item[name].type == "armor" then
        return slot.insert({name = name, count = 1}) > 0
    end
    return false
end

-- Start wrecks of the map: the list kept at the crash fill, for older maps the wrecks tracked by fires.
local function start_wrecks()
    local list = {}
    local bnl = storage.bnl
    for _, entity in ipairs(bnl.start_wrecks or {}) do list[#list + 1] = {entity = entity} end
    if not bnl.start_wrecks and bnl.fire then
        for _, rec in pairs(bnl.fire.wrecks) do list[#list + 1] = {entity = rec.entity} end
    end
    local ship = storage.shipwreck and storage.shipwreck.ship
    if ship then list[#list + 1] = {entity = ship} end
    if bnl.fire then
        for _, item in ipairs(list) do
            local entity = item.entity
            if entity.valid then
                local rec = bnl.fire.wrecks[script.register_on_object_destroyed(entity)]
                item.rec = rec
            end
        end
    end
    return list
end

-- Takes every ammo stack out of the start wrecks and the ship (also ammo kept virtually by wrecks
-- without an inventory and the cargo held by the fire of a burning wreck) into a pool {name, count, quality}.
local function collect_wreck_ammo()
    local pool, total = {}, 0
    local function add(name, count, quality_name, health, ammo)
        pool[#pool + 1] = {name = name, count = count, quality = quality_name or "normal", health = health, ammo = ammo}
        total = total + count
    end
    for _, item in ipairs(start_wrecks()) do
        local entity = item.entity
        if entity.valid then
            local held = item.rec and item.rec.held
            for _, inventory in ipairs({entity.get_inventory(defines.inventory.chest) or false,
                held and held.valid and held or false}) do
                if inventory then
                    for i = 1, #inventory do
                        local stack = inventory[i]
                        if stack.valid_for_read and stack.type == "ammo" then
                            add(stack.name, stack.count, stack.quality.name, stack.health, stack.ammo)
                            stack.clear()
                        end
                    end
                end
            end
            local v = item.rec and item.rec.virtual
            if v and v.count > 0 and prototypes.item[v.name] and prototypes.item[v.name].type == "ammo" then
                add(v.name, v.count)
                item.rec.virtual = nil
            end
        end
    end
    return pool, total
end

-- Returns what did not fit (or nil).
local function give_stack(player, stack)
    if stack.count <= 0 then return nil end
    if not util.item_exists(stack.name) then return stack end
    if not prototypes.quality[stack.quality or "normal"] then stack.quality = "normal" end
    local inserted = insert(player, stack)
    if inserted < stack.count then
        return {name = stack.name, count = stack.count - inserted, quality = stack.quality,
            health = stack.health, ammo = inserted == 0 and stack.ammo or nil}
    end
    return nil
end

-- No guard remains: return the reserve to the crash site, not to an arbitrary
-- player who may later be assigned a former guard's index.
local function return_ammo(s, pool)
    if pool then
        s.ammo_returns = s.ammo_returns or {}
        for _, stack in ipairs(pool) do s.ammo_returns[#s.ammo_returns + 1] = stack end
    end
    if not s.ammo_returns then return end
    local ship = storage.shipwreck and storage.shipwreck.ship
    local position, surface = util.ship_position(), game.surfaces.nauvis
    if ship and ship.valid then position, surface = ship.position, ship.surface end
    if not (surface and surface.valid) then return end
    local remain = {}
    for _, stack in ipairs(s.ammo_returns) do
        if util.item_exists(stack.name) then
            if not prototypes.quality[stack.quality or "normal"] then stack.quality = "normal" end
            local dropped = surface.spill_item_stack({position = position, stack = stack,
                enable_looted = true, allow_belts = false, use_start_position_on_failure = true})
            for _, item in ipairs(dropped) do
                if item.valid and item.stack.valid_for_read then stack.count = stack.count - item.stack.count end
            end
        end
        if stack.count > 0 then remain[#remain + 1] = stack end
    end
    -- Keep failed returns out of the next guard's allocation. A later join or
    -- configuration change can recover a missing surface/item without polling.
    s.ammo_returns = remain[1] and remain or nil
end

local function release_reserve(s, index, player)
    local reserve = s.guard_reserve and s.guard_reserve[index]
    if not reserve then return end
    s.guard_reserve[index] = nil
    if not player then return_ammo(s, reserve); return end
    local total = 0
    for _, stack in ipairs(reserve) do
        local left = give_stack(player, stack)
        total = total + stack.count - (left and left.count or 0)
        if left then
            if util.item_exists(left.name) then spill(player, left) else return_ammo(s, {left}) end
        end
    end
    player.print({"bnl.guard-ammo", total}, {color = util.CHAT_COLOR})
end

-- The pool goes to the guards in equal shares, the remainder to the first one.
local function share_ammo()
    local s = state()
    if not (s and s.ammo_pool) or s.ammo_shared then return end
    scheduler.cancel("guard-ammo-share")
    local guards = {}
    for _, index in ipairs(s.guards or {}) do
        local player = game.get_player(index)
        if player and player.valid then guards[#guards + 1] = player end
    end
    local pool = s.ammo_pool
    s.ammo_pool = nil
    if not guards[1] then
        return_ammo(s, pool)
        return
    end
    -- A choice counts at the sharing deadline, but probation still gates
    -- delivery. A removed/timed-out player's share goes back to the crash.
    local waiting = {}
    for index, key in pairs(s.pending or {}) do
        if cfg.list[key] and cfg.list[key].wreck_ammo and not is_late(s, index) and game.get_player(index) then
            waiting[#waiting + 1] = index
        end
    end
    local recipients = #guards + #waiting
    if #waiting > 0 then s.guard_reserve = s.guard_reserve or {} end
    s.ammo_shared = true
    local got, rest = {}, {}
    for _, stack in ipairs(pool) do
        local part = math.floor(stack.count / recipients)
        if part > 0 then
            for _, index in ipairs(waiting) do
                local reserve = s.guard_reserve[index] or {}
                reserve[#reserve + 1] = {name = stack.name, count = part, quality = stack.quality, health = stack.health}
                s.guard_reserve[index] = reserve
            end
        end
        for i, player in ipairs(guards) do
            local count = part + (i == 1 and stack.count - part * recipients or 0)
            -- Only the leading magazine can be partly spent.
            local left = give_stack(player, {name = stack.name, count = count, quality = stack.quality,
                health = stack.health, ammo = i == 1 and stack.ammo or nil})
            got[i] = (got[i] or 0) + count
            if left then
                rest[#rest + 1] = left
                got[i] = got[i] - left.count
            end
        end
    end
    -- what a guard could not take goes to the first guard, only then onto the ground next to him
    for _, stack in ipairs(rest) do
        local left = give_stack(guards[1], stack)
        got[1] = got[1] + stack.count - (left and left.count or 0)
        if left then
            if util.item_exists(left.name) then spill(guards[1], left) else return_ammo(s, {left}) end
        end
    end
    for i, player in ipairs(guards) do
        player.print({"bnl.guard-ammo", got[i] or 0}, {color = util.CHAT_COLOR})
    end
end

scheduler.handler("guard-ammo-share", share_ammo)

-- Multiplayer: share once every connected player has chosen (or after config ammo_share_wait).
local function share_if_all_chose()
    local s = state()
    if not (s and s.ammo_pool) then return end
    for _, player in pairs(game.connected_players) do
        if not s.chosen[player.index] then return end
    end
    share_ammo()
end

-- Collects the ammo once there is a guard and the crash site is filled. Single player: at once to
-- the guard; multiplayer: shared among the guards chosen within config.professions.ammo_share_wait.
local function collect_for_guards()
    local s = state()
    if s.ammo_shared or not (s.guards and s.guards[1]) then return end
    if not (storage.shipwreck and storage.shipwreck.filled) then return end
    s.ammo_pool = s.ammo_pool or collect_wreck_ammo()
    if not game.is_multiplayer() then
        share_ammo()
    else
        if not scheduler.has("guard-ammo-share") then scheduler.after(cfg.ammo_share_wait, "guard-ammo-share") end
        share_if_all_chose()
    end
end

-- The crash site is filled (called by control.lua): a guard who chose before it takes the ammo now.
function M.on_start_ready()
    if state() then collect_for_guards() end
end

local function apply(player, key, late)
    local spec = cfg.list[key]
    local force = player.force
    for _, name in ipairs(spec.researched or {}) do
        local tech = force.technologies[name]
        if tech and not tech.researched then tech.researched = true end
    end
    for _, name in ipairs(spec.half or {}) do half(force, name) end
    for _, name in ipairs(spec.recipes or {}) do
        local recipe = force.recipes[name]
        if recipe then recipe.enabled = true end
    end
    -- RPG attribute levels (paranoidal-CodexRPG gift_levels: no skill points spent): {attribute, min, max}
    local rpg = remote.interfaces.RPG
    if rpg and rpg.gift_levels then
        for _, entry in ipairs(spec.rpg or {}) do
            remote.call("RPG", "gift_levels", player.index, entry[1], util.int({entry[2], entry[3] or entry[2]}))
        end
    end
    if late then return end
    local items = {}
    local water = cfg.water_kit and cfg.water_kit[1]
    for _, entry in ipairs(spec.items or {}) do
        -- water goes by M.give_water (at once, also during the probation), not with the kit
        if entry[1] ~= water and not (entry[2] == 1 and put_armor(player, entry[1])) then items[#items + 1] = entry end
    end
    give(player, items)
    if spec.wreck_ammo then
        local s = state()
        release_reserve(s, player.index, player)
        if not s.ammo_shared then
            s.guards = s.guards or {}
            s.guards[#s.guards + 1] = player.index
            collect_for_guards()
        end
    end
    local ship_state = storage.shipwreck
    local ship = ship_state and ship_state.ship
    for _, entry in ipairs(spec.ship_items or {}) do
        if util.item_exists(entry[1]) then
            if ship and ship.valid then util.supply(ship, entry[1], entry[2]) else give(player, {entry}) end
        end
    end
    if spec.repair_packs and ship_state then
        -- the first mechanic doubles the start repair packs, every further one adds a fixed number
        local s = state()
        s.mechanics = (s.mechanics or 0) + 1
        if s.mechanics > 1 then
            if ship_state.filled then
                start.add_repair_packs(ship_state, spec.repair_packs_more or 0)
            else
                ship_state.repair_bonus = (ship_state.repair_bonus or 0) + (spec.repair_packs_more or 0)
            end
        elseif ship_state.filled then
            start.add_repair_packs(ship_state, (ship_state.repair_total or 0) * (spec.repair_packs - 1))
        else
            ship_state.repair_multiplier = spec.repair_packs
        end
    end
    if spec.prospect then geology.prospect() end
    if spec.biofarm then pods.schedule_biofarm(player) end
end

-- Water for the start fires, ready in hand: the water kit (and the water of a profession's kit, the
-- biologist's) at once, also during the multiplayer probation, to every player whatever burns or not
-- (passengers and players without professions too). Once per player.
function M.give_water(player, key)
    local s = state()
    local kit = cfg.water_kit
    if not (s and kit and util.item_exists(kit[1])) or (s.watered and s.watered[player.index]) then return end
    s.watered = s.watered or {}
    s.watered[player.index] = true
    local count = kit[2]
    local spec = key and cfg.list[key]
    for _, entry in ipairs(spec and spec.items or {}) do
        if entry[1] == kit[1] then count = count + entry[2] end
    end
    give(player, {{kit[1], count}})
    -- Factorio 2.1: quick bar slots are addressed by page and slot (2.0 slot 1 = page 1, slot 1)
    if player.get_quick_bar_slot(1, 1) == nil then player.set_quick_bar_slot(1, 1, kit[1]) end
end

function M.choose(player, key)
    local s = state()
    if not (s and player and player.valid and M.enabled() and cfg.list[key]) or s.chosen[player.index] then return end
    s.chosen[player.index] = key
    s.open[player.index] = nil
    local frame = player.gui.screen[FRAME]
    if frame then frame.destroy() end
    local late = is_late(s, player.index)
    -- multiplayer: the first player to choose gets everything at once, the later ones after the
    -- probation (an extra quick login must not bring another kit and more research)
    if not late then M.give_water(player, key) end
    local first = s.first == nil
    if first then s.first = player.index end
    local wait = not first and util.probation_left(player) or 0
    if wait > 0 then
        s.pending = s.pending or {}
        s.pending[player.index] = key
        scheduler.after(math.max(60, wait), "profession-probation", {player = player.index, player_ref = player})
        player.print({late and "bnl.probation-profession-late" or "bnl.probation-profession", math.ceil(wait / 3600)},
            {color = util.CHAT_COLOR})
    else
        apply(player, key, late)
    end
    if s.paused and not next(s.open) then
        s.paused = nil
        game.tick_paused = false
    end
    local name = util.display_name(player)
    util.say({"bnl.profession-chosen", name, {"bnl-profession." .. key}}, false)
    if late then
        journal.add("profession-late", {name, {"bnl-profession." .. key}}, {silent = true})
    else
        journal.add("profession-" .. key, {name}, {silent = true})
    end
    share_if_all_chose()
    goals.brief(player)
end

scheduler.handler("profession-probation", function(job)
    local s = state()
    local key = s and s.pending and s.pending[job.player]
    if not key then return end
    local player = game.get_player(job.player)
    if job.player_ref and job.player_ref ~= player then return end
    local late = is_late(s, job.player)
    if not (player and player.valid) or (not late and util.since_landing() > config.probation.give_up) then
        s.pending[job.player] = nil
        s.forfeited = s.forfeited or {}
        s.forfeited[job.player] = true
        release_reserve(s, job.player)
        return
    end
    -- Late choices have no map-age deadline. Only a reconnect can advance
    -- online time, so don't leave an offline account on a permanent timer.
    if late and not player.connected then
        s.parked = s.parked or {}
        s.parked[job.player] = player
        return
    end
    local wait = player.connected and util.probation_left(player) or config.probation.check
    if wait > 0 then
        scheduler.after(math.max(wait, config.probation.check), "profession-probation", job)
        return
    end
    s.pending[job.player] = nil
    apply(player, key, late)
    player.print({late and "bnl.probation-done-late" or "bnl.probation-done"}, {color = util.CHAT_COLOR})
    share_if_all_chose()
end)

function M.retire(index)
    local s = state()
    if not s then return end
    release_reserve(s, index)
    for _, field in ipairs({"chosen", "open", "late", "pending", "parked", "watered", "forfeited"}) do
        if s[field] then s[field][index] = nil end
    end
    for i = #(s.guards or {}), 1, -1 do
        if s.guards[i] == index then table.remove(s.guards, i) end
    end
    -- Keep already-earned force bonuses and the first-choice marker.
    if s.paused and not next(s.open) then
        s.paused = nil
        game.tick_paused = false
    end
    if s.ammo_pool and not (s.guards and s.guards[1]) and not scheduler.has("guard-ammo-share") then
        scheduler.after(1, "guard-ammo-share")
    end
end

local function on_click(event)
    local element = event.element
    if not (element and element.valid) then return end
    local s = state()
    if not (s and s.open and s.open[event.player_index]) then return end
    local key = element.tags.bnl_profession
    if key and element.get_mod() == script.mod_name then M.choose(game.get_player(event.player_index), key) end
end

events.on(defines.events.on_gui_click, on_click)

-- Players created after the start window choose too, but get only the bonuses.
function M.allowed(player)
    return M.enabled() and util.since_landing() <= cfg.window
end

function M.mark_late(player)
    local s = state()
    if not (s and M.enabled()) or s.chosen[player.index] then return end
    s.late = s.late or {}
    s.late[player.index] = true
end

-- A player without a choice (late, reopened by M.migrate, or who left without choosing) gets the
-- window when joining. The migration also runs here, in case the map was loaded without a mod change.
function M.on_joined(player)
    M.migrate()
    local s = state()
    if s and s.parked and s.parked[player.index] == player then
        s.parked[player.index] = nil
        if s.pending and s.pending[player.index] then
            scheduler.after(util.probation_left(player), "profession-probation", {player = player.index, player_ref = player})
        end
    end
    if not (s and M.enabled() and storage.bnl.landing_tick) or s.chosen[player.index] then return end
    if not player.gui.screen[FRAME] then M.show(player) end
end

-- Once per older map (no late_rules): the passengers choose again (those made passengers
-- automatically could not choose; the window is past, so they are late), the mechanics get the RPG
-- levels added to the profession on 2026-11-08 (unless still on probation: apply gives them).
function M.migrate()
    local s = state()
    -- Disabled professions must leave the old state untouched, including the migration marker.
    if not M.enabled() then return end
    if s.ammo_returns then return_ammo(s) end
    if not (s.chosen and s.open and s.late) then M.init() end
    if s.late_rules then return end
    s.late_rules = true
    local late = util.since_landing() > cfg.window
    local reopened, mechanics = 0, 0
    for index, key in pairs(s.chosen) do
        if key == "passenger" then
            s.chosen[index] = nil
            if s.pending and s.pending[index] then
                s.pending[index] = nil
                scheduler.cancel("profession-probation", function(job) return job.player == index end)
            end
            if late then s.late[index] = true end
            reopened = reopened + 1
        end
    end
    local rpg = remote.interfaces.RPG
    for index, key in pairs(s.chosen) do
        if key == "mechanic" and not (s.pending and s.pending[index]) and rpg and rpg.gift_levels then
            for _, entry in ipairs(cfg.list.mechanic.rpg or {}) do
                remote.call("RPG", "gift_levels", index, entry[1], entry[2])
            end
            mechanics = mechanics + 1
        end
    end
    log("zzzparanoidal-start-bnl: professions reopened for " .. reopened .. " passengers, RPG levels to " .. mechanics .. " mechanics")
    if not storage.bnl.landing_tick then return end
    for _, player in pairs(game.connected_players) do M.on_joined(player) end
end

-- Resume a deferred migration as soon as professions are enabled, without requiring a rejoin.
events.on(defines.events.on_runtime_mod_setting_changed, function(event)
    local s = state()
    if not s then return end
    if event.setting == "bnl-start-pause" and s.paused and not util.enabled("bnl-start-pause") then
        s.paused = nil
        game.tick_paused = false
    end
    if event.setting ~= "bnl-start-professions" then return end
    if M.enabled() then
        M.migrate()
        for _, player in pairs(game.connected_players) do
            if not s.chosen[player.index] and not player.gui.screen[FRAME] then
                if not M.allowed(player) then M.mark_late(player) end
                M.show(player)
            end
        end
    else
        for index in pairs(s.open or {}) do
            local player = game.get_player(index)
            local frame = player and player.gui.screen[FRAME]
            if frame then frame.destroy() end
        end
        s.open = {}
        if s.paused then s.paused = nil; game.tick_paused = false end
    end
end)

-- Hook of the local test mod (pd-port21-diag only): late choice, migration and the mechanic's RPG levels.
if script.active_mods["pd-port21-diag"] then
    remote.add_interface("bnl-professions-test", {
        -- Old pre-landing saves can have no profession state at all. Prepare only
        -- the local fixture, without replaying the landing or issuing any kit/bonus.
        seed = function()
            local existed = state() ~= nil
            storage.bnl = storage.bnl or {}
            M.init()
            storage.bnl.landing_tick = storage.bnl.landing_tick or math.max(0, game.tick - cfg.window - 1)
            return existed
        end,
        -- set: {landing_shift = ticks to move the landing back, chosen = key or false, late = bool, migrated = bool}
        set = function(index, set)
            local s = state()
            if not s then return false end
            if set.landing_shift then storage.bnl.landing_tick = (storage.bnl.landing_tick or game.tick) - set.landing_shift end
            if set.chosen ~= nil then s.chosen[index] = set.chosen or nil end
            if set.late ~= nil then
                s.late = s.late or {}
                s.late[index] = set.late or nil
            end
            if set.migrated ~= nil then s.late_rules = set.migrated or nil end
            if s.pending then s.pending[index] = nil end
            return true
        end,
        get = function(index)
            local s = state()
            return s and {chosen = s.chosen[index], late = is_late(s, index), migrated = s.late_rules,
                landing = storage.bnl.landing_tick, window = cfg.window} or nil
        end,
        created = function(index)
            local player = game.get_player(index)
            if not M.allowed(player) then M.mark_late(player) end
            M.show(player)
        end,
        choose = function(index, key) M.choose(game.get_player(index), key) end,
        migrate = function() M.migrate() end,
        -- Only this mod can change its own runtime setting (LuaSettings contract).
        enabled = function(value) settings.global["bnl-start-professions"] = {value = value} end,
    })
end

commands.add_command("bnl-profession", {"bnl.profession-command"}, function(command)
    local player = command.player_index and game.get_player(command.player_index)
    if player and M.enabled() and not state().chosen[player.index] then M.show(player) end
end)

return M
