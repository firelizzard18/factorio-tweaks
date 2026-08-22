# Maglev trains on electrified rails — design

Locomotives that run off the electric network while they're on electrified rail, and fall back
to their own battery fuel when they aren't. No fuel-slot removal, no special-cased train logic,
and power consumption that shows up honestly in the electric statistics.

This describes the implementation as it stands: `prototypes/maglev.lua` (data stage) and
`scripts/maglev.lua` (control stage). It requires `se-space-trains` for the locomotive and
`minimalist-rails` for electrified rail; without either the feature is inert.

## The model

**The train is never powered directly by the rails.** There is an explicit layer of indirection,
and every useful behaviour here is a consequence of it rather than a separate trick.

Each locomotive has an associated hidden assembling machine — the *collector*. It draws
electricity from the rail network and slowly accumulates it into an **energy ball**: a single
item, crafted from no ingredients, representing a packet of collected energy. When a ball is
complete, script destroys it and credits the locomotive's burner with one quantum of *grid
power*, a separate fuel item. Then the collector starts the next ball.

If you dislike the ball, the equivalent framing is a locomotive with an onboard battery and a
charger: the charger draws from the rails, the battery drives the train. The ball makes the
packet explicit, which is what keeps the accounting checkable.

Everything else follows:

- **Grid power on electrified rail, batteries elsewhere.** The locomotive keeps its normal fuel
  slot and battery items and stays an ordinary burner locomotive throughout. Off electrified
  rail no balls arrive, so the engine pulls a battery from the slot by itself.
- **A stopped train draws nothing.** It stops burning, so script stops transferring, so the
  finished ball stays in the collector's output, so the collector — unable to start another
  craft — stops drawing. No idle check anywhere.
- **Brownouts throttle the train.** The collector crafts more slowly, so balls arrive more
  slowly than the train burns them. See *Brownout behaviour*.
- **Consumption is honest.** The collector is a real electric consumer, so it appears in the
  electric statistics at its real draw, with no bookkeeping to keep correct. It wears the
  locomotive's icon (set in `data-final-fixes`), so the line in the consumption breakdown reads
  as "maglev locomotive" rather than "assembling machine".

### Why the ball and the burned item are separate prototypes

`ethan-maglev-energy-ball` is what the collector produces and stalls on; `ethan-grid-power` is what
burns. Nothing ever burns the ball, and it carries no fuel properties at all. Keeping them apart
means the burned item's `fuel_value` and multipliers can be changed — or swapped for a ladder of
items, see below — without disturbing the collector's energy accounting.

### Why control-stage script at all

Three prototype-level constraints, none with a data-stage workaround:

1. `LocomotivePrototype.energy_source` accepts `burner` or `void` only. There is no electric
   option, because electric network membership is derived from a static bounding box against
   pole supply areas, and rolling stock moves.
2. `RailPrototype` has no fields affecting the train — no friction, no speed, no energy.
3. Prototype values are immutable after load. There is no per-entity power multiplier to flip.

What the design does avoid is the expensive part people assume is mandatory: spawning or moving
an entity per locomotive per tick to fake grid draw. Nothing here is created, destroyed or
teleported per tick.

## Foundation: minimalist-rails hidden poles

Consumed as-is; that mod needed no changes. `hidden-rail-pole` (surface rail) and
`hidden-rail-pole-invisible` (elevated rail) are deep copies of `small-electric-pole` with
`supply_area_distance = 0` — full network member, supplies nobody — no collision box, an empty
collision mask, and no pictures beyond an `integration_patch` decal.

`minimalist-rails`' own control script places one at each rail's position on build, destroys it
on removal, and wires it to the poles of `get_connected_rails()` with `defines.wire_origin.script`.
That origin ignores `maximum_wire_distance`, so connectivity follows rail topology rather than
proximity. This is load-bearing here too.

Consequence worth keeping: rails with no hidden pole — vanilla rails, other mods' rails — resolve
to no network, so "maglev only runs on maglev track" falls out for free.

## The prototypes

**Energy ball** (`ethan-maglev-energy-ball`) — `stack_size = 1`, hidden, no fuel properties. The
stack size does real work: an assembling machine stalls when its output slot cannot hold another
craft, so the collector produces exactly one and blocks.

It also self-destructs if it ever escapes: `spoil_ticks = 10` with no `spoil_result`, and
`preserve_products_in_machine_output` on the recipe freezes that timer while the ball waits in
the output slot. Same mechanism as biter eggs not ageing inside the spawner that laid them. The
timer starts the moment anything pulls the ball out, so a ball taken by hand in debug mode simply
vanishes. Spoilage is behind the `spoiling` feature flag, so without Space Age the deletion
silently doesn't happen — which fails open.

**Grid power** (`ethan-grid-power`) — its own `fuel_category`, written straight into
`burner.currently_burning`, never placed in the fuel inventory. `fuel_emissions_multiplier = 0`,
since the pollution was already emitted by whatever generated the electricity. Its `fuel_value`
is the cap on `remaining_burning_fuel`, so that value *is* the locomotive's buffer depth.

**Collector** (`ethan-maglev-collector`) — one assembling machine per locomotive.
`energy_source.drain = "0W"` so a blocked machine costs exactly nothing; no modules and
`allowed_effects = {}` so productivity cannot mint free energy; a small but **non-nil**
collision box with an empty collision mask, because supply-area coverage is decided by collision
box and an entity without one may never register as covered. A hidden placer item exists purely
for compatibility: some mods (Factory Planner, factoriolab-export) walk items to build an
entity→item map and crash on a crafting machine that has no entry.

**Supply pole** (`ethan-maglev-collector-pole`) — one per locomotive, co-located with its
collector. `supply_area_distance = 0.5` covers exactly the tile it sits on;
`maximum_wire_distance = 0` so nothing can reach it on its own — otherwise a player pole built
beside a parked pair would auto-connect and the train would draw from that network for ever.
Script wires pass `reach_check = false` and are unaffected.

**Locomotive** — `data-final-fixes` adds the grid-power fuel category to `space-locomotive`'s
burner. Nothing else gets it: an ordinary locomotive has no collector, so a fuel category it
could never be given any of would be pure noise.

### Sizing

Three numbers are coupled — how hard the collector draws, how long a ball takes, how deep the
buffer is — so `apply()` sets all three from a single wattage rather than letting them be tuned
individually. That wattage comes from the maglev locomotive's own `max_power` divided by its
burner `effectivity` (the burner consumes more than it delivers at the wheels; skipping the term
leaves every maglev about 5% short), times `headroom`.

- `craft_ticks = 10` — the granularity knob. The locomotive is powered in bursts one ball long,
  so a big slug once a second makes the train visibly surge while small frequent ones average
  into smooth thrust. The delivery sweep runs at this rate.
- `buffer_quanta = 3` — more than one, so a transfer never arrives to find the buffer already
  empty. An empty buffer means the engine lights a battery, and the transfer logic won't displace
  one of those.
- `headroom = 1.1` — over-supply is free. The buffer fills, the transfer guard refuses to top it
  up, the collector stalls and draws nothing; average draw still settles at what the train burns.
- `efficiency = 0.9` — delivery loss. The collector draws `power / efficiency` while the ball is
  still worth `power`, so the control stage must not derive the quantum from the collector's
  draw; it divides the fuel item's `fuel_value` by `buffer_quanta` instead, which is the one
  constant the two stages have to keep in step. Unlike headroom, this one is not free: it compounds with the
  burner's own 95% for 85.5% grid-to-wheel, the low end of a real 750V DC third rail. The
  engine's 95% is paid by batteries too, so what maglev costs over hauling them is this 10%.

## Runtime

One `pole + collector` pair per locomotive, created on build and **never moved**. Script wires
ignore distance, so network membership follows the wire rather than position; the only thing that
ever changes is which rail pole the copper wire attaches to.

Pairs park in a far corner of the surface (`park_origin`, one slot per `unit_number`, two tiles
apart), not at the locomotive. The pole's supply area is one tile, and a rail yard builds
locomotives on the same spot over and over — two pairs sharing a tile means a consumer covered by
poles on two networks, which joins one and stays, so locomotive B's collector would quietly draw
from locomotive A's network. Those chunks are never generated: `create_entity` doesn't run mapgen
and entity updates aren't gated on generation, so the pairs run normally and nothing charts them.
Space platforms are the exception — the surface is only as big as the platform, so pairs park in
place there.

Two periodic passes:

- **Sweep, 60 ticks.** For each pair: reap invalid locomotives, rebuild a pair whose entities
  another mod deleted, then look up `train.front_end.rail` →
  `find_entities_filtered{position = rail.position}` → that rail's hidden pole, and rewire if it
  differs from the one currently attached. No rail pole means unelectrified track, and the
  locomotive is cut loose onto batteries. Crossing from electrified to plain rail doesn't fire
  `on_train_changed_state`, which is why this can't be event-driven.
- **Deliver, 10 ticks.** For each pair with a finished ball waiting: clear the output slot and
  add one quantum to `remaining_burning_fuel`, setting `currently_burning` first if nothing is
  burning.

`maglev.init()` also adopts locomotives with no pair (mod added to an existing save) and destroys
stray collectors and poles nothing points at — invisible entities that would otherwise draw
power for a train that no longer exists.

### Self-regulation

No `active` flag management, no speed checks, no train-state tracking. Consumption is driven
entirely by extraction rate:

- Stopped train → burner still has fuel → script takes nothing → output slot stays occupied →
  collector blocked → zero draw.
- Moving train → burner drains → script takes the ball → collector unblocks and crafts one more.
- Brownout → collector crafts slower → balls arrive slower → less power.

Two properties of `transfer` are what make this exact rather than approximate:

- **Additive, one quantum at a time**, rather than topping `remaining_burning_fuel` up to full.
  A top-up over-bills: a locomotive at half throttle drains half the buffer, still qualifies,
  and gets charged a whole ball — twice the power for half the work.
- **Only when there's room for a whole quantum.** A locomotive at half throttle makes room every
  other delivery and so draws half the power, and joules burnt equal joules collected at any
  throttle.

Worst-case latency after a grid failure is one quantum, after which the loco falls back to
batteries.

## Partially burnt batteries: the cheap answer was taken

A locomotive running on batteries reaches electrified rail mid-battery. Overwriting
`currently_burning` destroys that battery along with whatever fraction was unburnt — writing
`currently_burning` doesn't return the displaced item to the inventory, and writing `nil` voids
it without even producing a burnt result.

`transfer` therefore **refuses to touch a burner that is mid-battery** and waits for it to
finish. The cost is up to one battery of delay before grid power engages, and one battery burnt
that didn't need to be. Given a battery is a small item and the transition is rare, that is the
whole fix.

The alternative — stash `{name, quality, remaining_burning_fuel}` in `storage` and restore it
when balls stop arriving — was rejected because the accounting around it is genuinely hard:

- **Double displacement.** If the sweep misses its window the engine pulls a *fresh* battery on
  its own and the next transfer displaces that one too: two batteries owed, one stash slot.
- **Restore races the engine.** When the last ball runs out the engine lights a battery before
  the next sweep notices, and restoring the stash then displaces *that* one — the original bug,
  recursively.
- **Stash lifetime.** A train can run on grid power for hours with the stashed battery existing
  nowhere in the world, during which the locomotive can be mined, deconstructed or destroyed.
- **Quality** has to survive the round trip or players lose fuel tiers.

## Brownout behaviour

Under a brownout the collector crafts more slowly than the locomotive burns, so the train duty
cycles rather than running at reduced thrust. This is accepted behaviour and needs no code — it
is what the self-regulating design does by itself. `craft_ticks = 10` already makes the quantum
small enough that the flicker mostly averages out; the surge is only visible with a quantum
around a second.

The obvious knob doesn't exist: `fuel_acceleration_multiplier` and `fuel_top_speed_multiplier`
are `ItemPrototype` fields, immutable after load. There is no way to dial a burning fuel's
performance down at runtime. Two ideas were worked out in case duty cycling ever reads badly:

### Idea A — smaller quanta, delivered faster

Shrink the quantum until the on/off flicker happens every few ticks and averages into smooth
reduced thrust. This is effectively what the current `craft_ticks = 10` does at a fixed rate; a
finer version would use two tiers — a slow path for healthy locomotives and a fast path with
small quanta for ones detected as starved, which is usually empty and costs nothing.

Cheap and mechanically simple, but the train still gets full acceleration in its "on" phases, so
it reads as a stuttering healthy train rather than an underpowered one.

### Idea B — a ladder of fuel prototypes

Pre-generate N burn items spanning the satisfaction range and pick one at transfer time. Rung for
satisfaction ratio `r`: `fuel_acceleration_multiplier = r`, `fuel_value = Q / r` where `Q` is one
quantum. Burn duration works out to `1/r`, matching the craft time, so the train runs continuously
at `r` thrust with no gaps. Both fields have to vary together, since `remaining_burning_fuel` is
clamped to `fuel_value`.

Nothing is predicted: the train is always burning ball N while the collector builds ball N+1, so
the measurement is retrospective by construction. Measuring `r` needs no timing arithmetic —
the fraction of sweeps where a finished ball is sitting in the output *is* `r`, one counter, and
it sidesteps the fact that elapsed-time math can't distinguish "collector was slow" from "train
was parked and not asking".

The separation of ball from burned item is what makes this possible without touching anything
upstream of the transfer: one ball, N burn items.

On "creating energy": a low rung mints an item worth more joules than the grid supplied. It
doesn't matter. The only number that has to be honest is the electricity, and the collector
already reports that. Half acceleration for twice the duration is the same integral of force
over time, so the extra joules never manifest as motion.

Quality was considered as an alternative to N prototypes —
`fuel_acceleration_multiplier_quality_bonus` exists and `currently_burning` accepts a quality —
and rejected: the rungs are uneven (0/1/2/3/5, legendary skips 4), other mods insert qualities,
the bonus only adjusts upward so normal has to be the floor, and the tooltip would read
"Legendary grid power".

The ladder rests on an assumption that was never measured: that locomotive fuel consumption is
independent of `fuel_acceleration_multiplier` — a loco burns `max_power / effectivity` whenever
the engine is on, and the multiplier scales force only. If that's wrong and consumption scales
with the multiplier, burn duration becomes `1/r²` and the rung should be `fuel_value = Q` flat
with the multiplier doing all the work. Both multipliers on `ethan-grid-power` are currently 1.0,
so nothing depends on this today. To measure, compare joules per second at full throttle on two
fuels with different multipliers:

```
/c local b=game.player.vehicle.burner b.currently_burning={name="coal",quality="normal"} b.remaining_burning_fuel=6000000 local t,f=game.tick,b.remaining_burning_fuel script.on_nth_tick(60,function() game.print(("%.0f J/s"):format((f-b.remaining_burning_fuel)/((game.tick-t)/60))) end)
```

Repeat with `nuclear-fuel`. Equal J/s confirms the assumption.

## Cost

One pole and one assembling machine per locomotive. Poles are near-free; assembling machines are
among the more expensive per-entity updates, though a blocked one with `drain = 0` is idle. The
sweep is O(locomotives) per 60 ticks and the delivery pass O(locomotives) per 10 ticks, each
doing a couple of field reads and writes. A few hundred locomotives is nothing; a few thousand is
worth measuring.

## Out of scope

- **Locomotives changing surface.** Poles cannot wire across surfaces, so the pair would have to
  be recreated. Only reachable via rail teleporter mods.
- **`on_entity_cloned`.** Inherited from `minimalist-rails`: cloned surfaces get rails with no
  hidden poles, and there is no migration to backfill poles onto rails in existing saves.
- **Per-locomotive rail lookup.** `rail_pole_under` uses `train.front_end.rail`, so every
  locomotive in a consist gets the same answer regardless of where it physically sits — a long
  train half on electrified track is all-or-nothing on the front end's rail. Deliberate; a
  per-locomotive lookup is easy to add if it ever reads wrong.
- **One pole per electric network** instead of per locomotive. It would save entities, but
  collectors join by supply area rather than by wire, so every collector on a network would have
  to share one parking tile and a network split would require migrating them. The 1:1 pairing
  avoids all migration for the cost of some cheap poles.
- **`minimalist-rails`' neighbour search** filters on `type = "electric-pole"` rather than a
  name, so a player pole sitting at a rail's exact position gets script-wired into the rail
  network permanently, with a connection the player cannot cut.
