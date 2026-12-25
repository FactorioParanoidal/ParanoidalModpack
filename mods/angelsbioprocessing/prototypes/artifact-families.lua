-- The uncoloured (pink) precursor ends in -base, but neither small item
-- nor small recipe has that suffix. Keep the menu order independent of tiers.
return {
  {color = "red", metal = "copper", gem = "ruby", order = "a[red]"},
  {color = "yellow", metal = "gold", gem = "diamond", order = "b[yellow]"},
  {color = "orange", metal = "tungsten", gem = "topaz", order = "c[orange]"},
  {color = "blue", metal = "cobalt", gem = "sapphire", order = "d[blue]", needs_paste = true},
  {color = "purple", metal = "titanium", gem = "amethyst", order = "e[purple]", needs_paste = true},
  {color = "green", metal = "zinc", gem = "emerald", order = "f[green]", needs_paste = true},
  {color = "base", metal = "iron", order = "g[base]"},
}
