# RITEG — Paranoidal working copy

A RITEG is a sealed electric-energy interface. It does not consume items while placed. The energy reserve in `RITEG-model.lua` is used to calculate the decay curve, not a second electric buffer. Initial watts are the placed generator's hit points multiplied by 1,000. The original quality rule multiplies the reserve by `1 + 0.3 × quality.level`.

| Variant | Normal nominal output | Base reserve | Fuel per recharge | Spent casings |
|---|---:|---:|---:|---:|
| `RITEG-1` | 600 kW | 40 GJ | 5 uranium cells | 1 |
| `RITEG-cyan` | 6 MW | 200 GJ | 10 MOX cells | 10 |
| `RITEG-breeder` | 600 kW | 40 GJ | 10 breeder cells | 10 |

Optional variants require their fuel, depleted cell and research. A prototype's output limit is separate from calculated production. The half-life in seconds is `reserve × ln(2) / initial watts`. Output halves per half-life even off-grid. A single generator is considered per tick. The time since placement, not the number of visits, determines the next power value. Damage is not repaired by the decay service.

## Replacement

The global threshold is a percentage of maximum health. Zero disables automatic orders. The standalone default is 25%; the Paranoidal preset can change the default to 15%. A manual deconstruction or upgrade is not an automatic replacement. A successful automatic order tracks the specific ghost, surface, position, force and quality. Cancelling the order holds that unit until the global threshold changes. A force merger transfers the order only while its tracked ghost still matches the generator's position, surface and quality. Moving the ghost is not a request to deconstruct a different generator. If the ownership tag changes or another script adds a tag or item request, the automatic order is withdrawn without deleting the edited ghost. The script does not refund fuel or convert the old generator into a fresh one.

Existing active records retain their original curve when possible. A legacy retirement registration alone contains no timestamp or ghost reference: current power can be used as an approximation, but an unowned old ghost is not deleted. A clone shares the source curve, not its heating accessory, pending order or light. The heater is conditional on the freezing feature and its startup setting.

These are the intended rules of an untested working copy. Electric throughput, interactions with robot dispatch and external scripts, recovery of old registrations and the thermal footprint have not been established in the game.
