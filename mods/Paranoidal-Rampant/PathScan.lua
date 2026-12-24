-- Both AI generations use the same strip order, but own their pass constants.
return function(constants)
    local size = constants.CHUNK_SIZE
    local centre = math.floor(size / 2)
    local offsets = {centre}
    for i = 0, size do
        if i ~= centre then offsets[#offsets + 1] = i end
    end

    return function(chunk, map, blockingTiles)
        local surface, universe = map.surface, map.universe
        local cliffs, tiles = universe.filteredEntitiesCliffQuery, universe.filteredTilesPathQuery
        -- Upgrade gives both filters the same mutable strip; the area-wide tile
        -- count is a separate query and only proves the interior clear.
        local lo, hi = cliffs.area[1], cliffs.area[2]
        local x, y = chunk.x, chunk.y
        local right, bottom = x + size, y + size
        local whole = universe.filteredTilesQuery
        local clearInside = blockingTiles == 0 and whole.collision_mask == tiles.collision_mask
            and whole.area[1][1] == x and whole.area[1][2] == y
            and whole.area[2][1] == right and whole.area[2][2] == bottom
        local countCliffs, countTiles = surface.count_entities_filtered, surface.count_tiles_filtered
        local col, row = false, false
        local northSouth, eastWest = false, false
        local cliffFree, checked = false, false
        for axis = 1, 2 do
            local start = axis == 1 and x or y
            lo[1], lo[2], hi[1], hi[2] = x, y, right, bottom
            for i = 1, #offsets do
                -- Leave the common two-centre scan alone. After two failed
                -- strips on water, one negative query covers both axes AND
                -- their outer fallback strips. A hit proves nothing narrower.
                if i == 3 and not checked then
                    lo[1], lo[2], hi[1], hi[2] = x, y, right + 1, bottom + 1
                    cliffFree = countCliffs(cliffs) == 0
                    checked = true
                    hi[1], hi[2] = right, bottom
                end
                local offset = offsets[i]
                lo[axis], hi[axis] = start + offset, start + offset + 1
                if not cliffFree and countCliffs(cliffs) ~= 0 then
                    checked = true -- a known cliff rules out the negative shortcut
                elseif (clearInside and offset < size) or countTiles(tiles) == 0 then
                    -- An outer strip allows passage but not a colony lane.
                    local lane = offset < size and offset or false
                    if axis == 1 then northSouth, col = true, lane else eastWest, row = true, lane end
                    break
                end
            end
        end
        local pass = northSouth and (eastWest and constants.CHUNK_ALL_DIRECTIONS or constants.CHUNK_NORTH_SOUTH)
            or (eastWest and constants.CHUNK_EAST_WEST or constants.CHUNK_IMPASSABLE)
        chunk.colonyCol, chunk.colonyRow, chunk.terrainPass = col, row, pass
        return pass
    end
end
