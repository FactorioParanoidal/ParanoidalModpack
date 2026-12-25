-- Custom Planners to set some special Tiles
local SelectionPlanner = {}

SelectionPlanner.name = BPSB.pfx .. "selection-planner"
SelectionPlanner.pfx = BPSB.pfx .. "sp-"

SelectionPlanner.forTiles = SelectionPlanner.pfx .. "tile"
SelectionPlanner.forEntities = SelectionPlanner.pfx .. "entity"

--- @class ThingWithQuality
--- @field name string
--- @field quality string | nil

-- Whether the Thing is a Selection Planner
---@param name string
---@return boolean
function SelectionPlanner.IsSelectionPlanner(name)
    return name == SelectionPlanner.forTiles or name == SelectionPlanner.forEntities
end

---@param player LuaPlayer
---@param guiElementName string
---@return ThingWithQuality | nil
local function GetSelectedPrototypeNameAndQuality(player, guiElementName)
    local selector = ToggleGUI.FindByName(player, guiElementName)
    if selector == nil or selector.type ~= "choose-elem-button" then return end
    local selected = selector.elem_value
    if selected == nil then return end
    if type(selected) == "string" then return { name = selected} end
    if type(selected) == "table" then return { name = selected.name, quality = selected.quality } end
    return nil
end

-- Set Tiles in a certain area to checkerboard lab tiles
---@param surface LuaSurface
---@param area BoundingBox
local function SetLabTilesInArea(surface, area)
    surface.destroy_decoratives({ area = area })
    surface.build_checkerboard(area)
end

-- Set all Tiles in a certain area
---@param surface LuaSurface
---@param area BoundingBox
---@param name string
local function SetTilesInArea(surface, area, name)
    if name == "lab-dark-1" or name == "lab-dark-2" then
        SetLabTilesInArea(surface, area)
        return
    end
    local tiles = {}
    local x0, y0 = math.floor(area.left_top.x), math.floor(area.left_top.y)
    local x1, y1 = math.max(x0, math.ceil(area.right_bottom.x) - 1), math.max(y0, math.ceil(area.right_bottom.y) - 1)
    for x = x0, x1 do
        for y = y0, y1 do
            tiles[#tiles + 1] = {name = name, position = {x, y}}
        end
    end
    surface.destroy_decoratives({ area = area })
    surface.set_tiles(tiles, true, true, true, true)
end

-- MapGenSize accepts numeric values and the named map-generator presets.
local richness = {none = 0, normal = 1, medium = 1, regular = 1}
for _, names in ipairs({{"low", "high"}, {"small", "big"}, {"poor", "good"}}) do
    richness[names[1]], richness[names[2]] = 1 / math.sqrt(2), math.sqrt(2)
    richness["very-" .. names[1]], richness["very-" .. names[2]] = 0.5, 2
end

-- Determine how many entities to spawn at each point
---@param prototype LuaEntityPrototype
---@param dense boolean
---@return number
local function GetEntityDensity(prototype, dense)
    local density = 1
    if prototype.type == "resource" then
        local placement = prototype.autoplace_specification
        density = (dense and 2 or 1) * math.max(
            5000,
            placement and placement.placement_density or 0,
            prototype.minimum_resource_amount or 0,
            prototype.normal_resource_amount or 0
        )
        local max_richness = 0
        local name, control = prototype.name, placement and placement.control
        local function consider(map)
            local controls = map and map.autoplace_controls
            local entry = controls and (controls[control] or controls[name])
            if not entry then return end
            local value = entry.richness
            max_richness = math.max(max_richness, tonumber(value) or richness[value] or 0)
        end
        for _, planet in pairs(game.planets) do consider(planet.prototype.map_gen_settings) end
        for _, surface in pairs(game.surfaces) do consider(surface.map_gen_settings) end
        if max_richness <= 0 then max_richness = 1 end
        density = density * max_richness
    end
    return math.max(1, math.min(4294967295, math.floor(density)))
end

-- Determine how often to spawn entities
---@param prototype LuaEntityPrototype
---@param dense boolean
---@return MapPosition
local function GetEntitySpacing(prototype, dense)
    local box = prototype.map_generator_bounding_box
    local spacing = 1.5
    if prototype.type == "resource" then spacing = 1 end
    if dense then spacing = 1 end
    return {
        x = spacing * math.max(1, math.ceil(box.right_bottom.x - box.left_top.x)),
        y = spacing * math.max(1, math.ceil(box.right_bottom.y - box.left_top.y)),
    }
end

-- Add a large amount of Entities in a certain area
---@param surface LuaSurface
---@param area BoundingBox
---@param thing ThingWithQuality
---@param dense boolean
local function AddEntitiesInArea(surface, area, thing, dense, allowed)
    local prototype = prototypes.entity[thing.name]
    if not prototype then return end
    local density = GetEntityDensity(prototype, dense)
    local spacing = GetEntitySpacing(prototype, dense)
    local left, top = area.left_top.x, area.left_top.y
    local width, height = area.right_bottom.x - left, area.right_bottom.y - top
    for i = 0, math.max(0, math.ceil(width / spacing.x) - 1) do
        local x = left + i * spacing.x
        for j = 0, math.max(0, math.ceil(height / spacing.y) - 1) do
            if not allowed() then return end
            local y = top + j * spacing.y
            surface.create_entity({
                name = thing.name,
                position = { x = x, y = y },
                amount = density,
                quality = thing.quality,
                raise_built = true,
            })
        end
    end
end

-- Remove all Entities of a certain type in a certain area
---@param surface LuaSurface
---@param area BoundingBox
---@param selection ThingWithQuality
---@param more boolean
local function RemoveEntitiesInArea(surface, area, selection, more, allowed)
    if not prototypes.entity[selection.name] then return end
    local filters = {area = area}
    if more then surface.destroy_decoratives({area = area})
    else filters.name, filters.quality = selection.name, selection.quality end
    for _, entity in pairs(surface.find_entities_filtered(filters)) do
        if not allowed() then return end
        if entity.valid and entity.surface == surface and God.PrepareRemoval(entity) and allowed() then
            entity.destroy{raise_destroy = true}
        end
    end
end

-- Create a Selection Planner for a specific Player
---@param element LuaGuiElement
---@param player LuaPlayer
local function GiveSelectionPlannerToPlayer(element, player)
    if element.type ~= "choose-elem-button" or not Lab.GetActorRole(player, player.surface) then return false end
    if ToggleGUI.FindByName(player, element.name) ~= element then return false end
    if element.elem_value == nil then return false end
    local tool
    if element.elem_type == "tile" then
        tool = SelectionPlanner.forTiles
    elseif element.elem_type == "entity" or element.elem_type == "entity-with-quality" then
        tool = SelectionPlanner.forEntities
    end
    if not tool or not player.clear_cursor() then return false end
    local cursor = player.cursor_stack
    return cursor ~= nil and cursor.set_stack({ name = tool })
end

-- Create a Selection Planner when something is chosen from the GUI
---@param event EventData.on_gui_elem_changed
function SelectionPlanner.OnPrototypeSelected(event)
    local element = event.element
    local player = game.players[event.player_index]
    if element.valid and (element.name == ToggleGUI.entitySelectionPlannerGenerator
        or element.name == ToggleGUI.tileSelectionPlannerGenerator)
    then
        return GiveSelectionPlannerToPlayer(element, player)
    end
end

-- Create a Selection Planner when middle-clicking the element
---@param event EventData.on_gui_click
function SelectionPlanner.OnGuiClick(event)
    if event.button ~= defines.mouse_button_type.middle then return false end
    local element = event.element
    local player = game.players[event.player_index]
    if element.valid and (element.name == ToggleGUI.entitySelectionPlannerGenerator
        or element.name == ToggleGUI.tileSelectionPlannerGenerator)
    then
        return GiveSelectionPlannerToPlayer(element, player)
    end
end

-- Determine what the planner was meant to do, then do it
---@param event EventData.on_player_selected_area | EventData.on_player_alt_selected_area | EventData.on_player_reverse_selected_area | EventData.on_player_alt_reverse_selected_area
function SelectionPlanner.OnAreaSelected(event)
    if not SelectionPlanner.IsSelectionPlanner(event.item) then return false end
    local player = game.players[event.player_index]
    local surface = event.surface
    local owner = Lab.Registered(surface)
    local epoch = owner and owner.orderEpoch
    -- Building and erasing can synchronously hand control to other mods.
    -- Never finish a selection for a new owner or for a player who left.
    local function allowed()
        return player and player.valid and player.surface == surface and owner and owner.orderEpoch == epoch
            and Lab.Registered(surface) == owner and Lab.GetActorRole(player, surface)
    end
    if not allowed() then return false end
    local alt = event.name == defines.events.on_player_alt_selected_area or event.name == defines.events.on_player_alt_reverse_selected_area
    local reverse = event.name == defines.events.on_player_reverse_selected_area or event.name == defines.events.on_player_alt_reverse_selected_area
    if event.item == SelectionPlanner.forTiles then
        if reverse then
            SetLabTilesInArea(event.surface, event.area)
        else
            local selection = GetSelectedPrototypeNameAndQuality(player, ToggleGUI.tileSelectionPlannerGenerator)
            if not selection then return false end
            SetTilesInArea(event.surface, event.area, selection.name)
        end
        return true
    elseif event.item == SelectionPlanner.forEntities then
        local selection = GetSelectedPrototypeNameAndQuality(player, ToggleGUI.entitySelectionPlannerGenerator)
        if not selection then return false end
        if reverse then
            RemoveEntitiesInArea(surface, event.area, selection, alt, allowed)
        else
            AddEntitiesInArea(surface, event.area, selection, alt, allowed)
        end
        return true
    end
end

return SelectionPlanner
