local shuttles = require('prototypes.shuttles')
-- Fabricator construction is registered alongside the orbital components.
data:extend({shuttles.assembly(1), shuttles.assembly(2), shuttles.assembly(3)})
