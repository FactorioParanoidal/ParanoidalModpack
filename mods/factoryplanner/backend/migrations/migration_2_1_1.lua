-- Each version boundary converts the previous precision once. Both registered
-- steps keep the same rounding and detach the maps of older shared clones.
return require("backend.migrations.migration_2_0_44")
