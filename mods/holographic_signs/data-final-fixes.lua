if mods["space-exploration"] then
    local containers = data.raw.container
    local sign, chest = containers.hs_holo_sign, containers["iron-chest"]
    if sign and chest then
        sign.collision_mask = chest.collision_mask and table.deepcopy(chest.collision_mask) or nil
    end
end
