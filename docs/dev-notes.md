# Dev notes

## TODO

- Remove all the LTL references
- Put tweaks behind settings

## Maglev grid power

The design and its rationale are in [maglev.md](maglev.md). What follows is the
stuff a maintainer needs that isn't design: engine facts that are easy to get
wrong, known rough edges, and the things that would bite a refactor.

Requires `minimalist-rails` for electrified rail and `se-space-trains` for the
locomotive; both are optional dependencies and the feature is inert without
them. The rail-side hookup piggybacks on the hidden poles `minimalist-rails`
creates at each rail's position.

### Engine facts this depends on

Checked against the 2.1 definitions and in game:

- **`LuaTrain.front_rail`/`back_rail` don't exist in 2.0+.** `front_end`/`back_end`
  are `LuaRailEnd`, and `.rail` is the field.
- **`currently_burning` is read/write with asymmetric types** — reads give an
  `ItemIDAndQualityIDPair` (hence `burning.name.name` for the string), writes take
  an `ItemWithQualityID`. Writing nil voids the item without a burnt result, which
  is why `transfer` never clears it.
- **Writes to `remaining_burning_fuel` silently do nothing when nothing is
  burning**, so `currently_burning` has to be set first — and it's clamped to the
  burning item's `fuel_value`, which is what makes that value the buffer depth.
- **A locomotive runs on an empty fuel inventory** as long as script sets both
  burner fields.
- **Supply-area coverage is decided by collision box.** The collector's 0.4×0.4
  box with an empty collision mask does join the rail network; a nil box may not.
- **`connect_to(target, false, …)` bypasses reach.** The pair's pole
  (`maximum_wire_distance = 0`) wires to rail poles at arbitrary distance.
- **A stalled assembling machine draws nothing** — with `drain = "0W"` it reads
  zero in the electric statistics, not `drain`-level idle. Everything
  self-regulating rests on this.
- **`preserve_products_in_machine_output` freezes spoilage** for as long as the
  product sits in the machine's output slot. Without it the ball would rot in
  place, the collector would unblock, and a parked train would draw power
  forever.
- **2.1 recipes take `categories` (an array), not `category`.**
- **`minimalist-rails` creates its hidden poles at exactly the rail's position**,
  so the `find_entities_filtered{position = rail.position}` lookup is the same one
  that mod uses on itself.

### Known rough edges

- **Whole-train electrification.** `rail_pole_under` uses `train.front_end.rail`,
  so a long train half on electrified track is all-or-nothing on the front end's
  rail. Deliberate; per-locomotive lookup is easy to add.
- **Battery displacement is avoided, not solved.** `transfer` refuses to touch a
  burner that's mid-battery, so entering electrified track costs up to one battery
  of delay and one battery burnt that didn't need to be. maglev.md has why the
  stash-and-restore version wasn't built.
- **Brownouts duty-cycle the train** rather than reducing thrust. Depends on
  crafting speed scaling proportionally with electric satisfaction. maglev.md has
  the two smoothing schemes that were worked out but not built.
- **Spoilage is behind the `spoiling` feature flag**, so without Space Age the
  ball's self-destruct silently doesn't happen. Fails open — the ball only ever
  escapes the collector by hand in debug mode.
- **No `on_entity_cloned` handling and no surface-change support** — both
  inherited gaps.

### Performance

The sweep is O(locomotives) per 60 ticks and the delivery pass O(locomotives) per
10 ticks, doing one `find_entities_filtered` and a couple of field writes each;
nothing is created, destroyed or teleported per tick. The cost that isn't visible
in that number is one assembling machine per locomotive — among the more expensive
per-entity updates even when blocked. A few hundred locomotives is nothing, a few
thousand is worth measuring.

### Debug settings

Both startup, both default false, both in [settings.lua](settings.lua):

- `ltl-maglev-debug-visible` renders the collectors, poles and copper wires, so
  you can see which network a train is actually attached to. The sprites it uses
  are vanilla placeholders.
- `ltl-maglev-debug-park-in-place` leaves each pair where its locomotive was
  built instead of out in the hinterlands. Carries the tile-sharing bug that
  far-parking exists to avoid, so it's for looking, not for playing.

Outside debug mode the collector wears the locomotive's icon, so maglev draw
shows up in the electric statistics as a maglev locomotive.

## Note on prototype names

Everything moved here from the previous mod kept its `ltl-` prototype, setting,
and locale prefixes. Renaming them would invalidate every existing save that has
a maglev collector, a grid power item, or a debug setting set.
