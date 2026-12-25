local tip = (data.raw["tips-and-tricks-item"] or {})["quality-probabilities"]
if mods["quality"] and tip then
  tip.simulation = {
    init_update_count = 120,
    init = [[
      player = game.simulation.create_test_player{name = "Quality Manager"}
      player.teleport({-7.5, 0})
      game.simulation.camera_player = player
      game.simulation.camera_position = {0, 0.5}
      game.simulation.camera_alt_info = true
      game.simulation.camera_player_cursor_position = player.position
      game.simulation.hide_cursor = true
      player.character.direction = defines.direction.south

      game.surfaces[1].create_entities_from_blueprint_string
      {
        string = "0eNp9UV9vgyAQ/y73jE2tYjq+ymIM6sVeBocD7WYM331Y13QvLuHl+P09WKE1M46eeAK1AnWOA6j3FQINrM12x9oiKNAhoG0N8ZBZ3d2IMSsgCiDu8RtUHmsByBNNhLvDY1ganm2LPhHEv04CRheS2PGWuRmeLycpYAFVnGTK8djRuMnJO84G1D77uiEaeELN56xNSkwUdt7qDaEJ7d6G+j+7/DIz6/rZPPfYqYnJDfE9tXd+2aWvqRQQJt19gDpHcYDkh8jlECliHdOp9xqp4etXBNzRh8e7XK55eS1kVVWllG8yxh9sPJXs",
        position = {-8, 2}
      }

      local function show_probabilities()
        local levels, index, quality = {}, {}, prototypes.quality.normal
        while quality and not index[quality.name] do
          levels[#levels + 1] = quality
          index[quality.name] = #levels
          quality = quality.next
        end

        local frame = player.gui.screen.add{type = "frame", caption = {"tips-and-tricks-simulation.quality-calculation"}, direction = "vertical"}
        frame.auto_center = true
        local inner = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
        -- Keep the five-grade grid for Quality. On a longer ladder use
        -- relative gains and page through the input grades in the same grid.
        local columns, rows = math.min(5, #levels), math.min(8, #levels)
        local relative = #levels > columns
        local grid = inner.add{type = "table", column_count = columns + 1, style = "bordered_table"}
        grid.add{type = "label", caption = {"tips-and-tricks-simulation.input"}, style = "bold_label"}
        local gains = {"+0", "+1", "+2", "+3", "≥ +4"}
        for j = 1, columns do
          local label = relative and gains[j] or {"tips-and-tricks-simulation.chance", "[item=iron-gear-wheel,quality=" .. levels[j].name .. "]"}
          grid.add{type = "label", caption = label, style = "bold_label"}
        end
        local effect = (prototypes.item["bob-quality-module-5"].get_module_effects("normal").quality or 0) * 6
        local header = string.rep("[item=bob-quality-module-5]", 6)
        local data, cells = {}, {}
        for i, base in ipairs(levels) do
          local sums = {}
          for name, chance in pairs(base.get_roll_chances(effect)) do
            local j = index[name]
            if j and j >= i then
              local col = relative and math.min(columns, j - i + 1) or j
              sums[col] = (sums[col] or 0) + chance
            end
          end
          local row = {header .. " [item=iron-plate,quality=" .. base.name .. "]"}
          for col = 1, columns do
            local p = sums[col] or 0
            row[col + 1] = p <= 0 and "" or p < 0.0001 and "<0.01%" or string.format("%.2f%%", p * 100)
          end
          data[i] = row
        end
        for i = 1, rows do
          local row = {}
          for j = 1, columns + 1 do row[j] = grid.add{type = "label", caption = data[i][j]} end
          cells[i] = row
        end
        if #levels > rows then
          local offset = 0
          script.on_nth_tick(300, function()
            offset = offset + rows
            if offset >= #levels then offset = 0 end
            for i, row in ipairs(cells) do
              local values = data[offset + i]
              for j, cell in ipairs(row) do cell.caption = values and values[j] or "" end
            end
          end)
        end
      end

      show_probabilities()
    ]],
  }
end
