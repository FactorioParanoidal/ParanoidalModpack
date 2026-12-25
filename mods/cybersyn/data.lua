--By Mami
flib = require("__flib__.data-util")

require("scripts.constants")
require("prototypes.item")
require("prototypes.tech")
require("prototypes.entity")
require("prototypes.signal")
require("prototypes.sprite")
require("prototypes.misc")

require("prototypes.gui-style")
require("prototypes.trains-style")
require("prototypes.network-status")

data:extend({
	combinator_entity,
	combinator_out_entity,
	combinator_item,
	combinator_recipe,
	cybersyn_tech,
	subgroup_signal,
	priority_signal,
	r_threshold_signal,
	r_fluid_threshold_signal,
	locked_slots_signal,
	reserved_fluid_capacity_signal,
	both_wagon_sprite,
	combinator_muted_sprite,
	missing_train_icon,
	lost_train_icon,
	nonempty_train_icon,
	provider_id_item,
	requester_id_item,
	refueler_id_item,
})
