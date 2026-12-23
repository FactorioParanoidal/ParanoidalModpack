local resource_names = {
  "bob-tin-ore", "bob-lead-ore", "bob-quartz", "bob-silver-ore", "bob-zinc-ore",
  "bob-gold-ore", "bob-bauxite-ore", "bob-rutile-ore", "tungsten-ore",
  "bob-nickel-ore", "bob-cobalt-ore", "bob-gem-ore",
  "bob-lithia-water", "bob-ground-water", "bob-thorium-ore",
}

remote.add_interface("bobores", {
  Regenerate = function()
    local requested = {""}
    for _, name in ipairs(resource_names) do
      local prototype = prototypes.entity[name]
      -- The Bob data stage deliberately leaves the Vulcanus deposit to
      -- Space Age. The shared ID is not a request to regenerate that deposit.
      local owned = name ~= "tungsten-ore" or not script.active_mods["space-age"]
      if owned and prototype and prototype.type == "resource" and prototype.autoplace_specification then
        game.regenerate_entity(name)
        requested[#requested + 1] = (#requested > 1 and ", " or "") .. name
      end
    end
    local notice = #requested > 1
      and {"bobores-notice.regeneration-requested", requested}
      or {"bobores-notice.no-regeneration"}
    for _, player in pairs(game.players) do
      player.print(notice)
    end
  end,
})
