# Ethan's Tweaks

Assorted tweaks to other mods and to the base game.

Alpha. It's been played for tens of hours in a real save, but it's still
in-progress and things may change; use at your own risk.

Dev notes, TODOs and known rough edges live in
[docs/dev-notes.md](docs/dev-notes.md).

## Maglev (se-space-trains, minimalist-rails)

se-space-trains locomotives draw from the electric network while they're on
electrified rail, and fall back to their battery packs when they aren't. Power
draw is metered, so a train only pulls what it's actually burning, and a parked
one pulls nothing. See [docs/maglev.md](docs/maglev.md) for the design and for
what it deliberately doesn't do.

## Intra-platform launch (Space Age)

A button beside the vanilla "drop to a planet" control that launches the player
from the space platform they're standing on to another platform parked at the
same location, riding a cargo pod.

### Known issues

- The button appears unconditionally when in remote view. Making it appear
  conditionally is error prone and "the button appears when you can't use it" is
  better than "the button doesn't appear when you want to use it".
- The animation is a bit derpy — the pod doesn't travel the way you'd expect it
  to. The transitions are hardcoded in the engine and there's nothing a mod can
  do about it.

## Molten reduction (Space Age)

Generates a reverse recipe for every single-molten-ingredient casting recipe:
plates plus carbon back into molten metal, at a 5% loss, with ingredient counts
rounded to clean numbers. Steel is excluded — productivity on it (from K2) would
create infinite resources.

## Krastorio 2

**EAF steel.** K2 routes all steel through coke, and coke comes from wood, so
anywhere without trees leaves you importing steel or scraping it out of
recycling. Electric arc furnace steelmaking is a real process that skips coke
and takes carbon directly, so this adds it as a wood-free route: more energy and
a worse ratio than the coke chain, available on any surface. Cerys is where it
matters most — no wood at all there — but the gap isn't specific to Cerys.

## Moshine

Moves the electromagnetic-plant prerequisite off planet discovery and onto the
magnet tech, so the neodymium route doesn't have to go through Fulgora.

## Cerys: Moon of Fulgora

- Recipe rewrites that take light oil out of the moon's chemistry and give
  methane something to do. See below.
- Restores `minable_flag` on repaired Fulgoran cryogenic plants and crushers so
  they can be picked up and moved.
- The Fulgoran teleporter, cryogenic plant and crusher can no longer leave
  Cerys. They're artifacts of Cerys and stay there.
- Whitelists logistic robots for orbital cargo drops, which Cerys allows only
  for construction robots.
- Turns the radiative heater into an actual radioisotope heater unit.
  Plutonium-238 comes out of its recipe, replaced by heat pipes, and becomes its
  fuel at 1 GJ a unit — the plutonium is the heat source, not a construction
  material. It no longer burns chemical fuel, no longer pollutes, and can be
  built anywhere; the fuel still has to come from Cerys.
- Adds a **plutonium breeder cell**, burnable only in the mixed oxide reactor,
  that eats uranium-238 and comes out ahead on plutonium-239. Plutonium becomes
  something you manufacture and scale instead of harvesting off the solar wind,
  and the ratio of breeder to mixed oxide cells you burn sets how much of your
  output is plutonium-238 versus plutonium-239. Also recolors the spent mixed
  oxide cell, and the fusion power cell if Space Age is present, to keep the
  fission and fusion lines apart.

### Recipe rewrites

All of these are Krastorio 2 aware and run in final fixes, so they land after
Cerys' own K2 compatibility pass.

**Methane ice dissociation** gives back methane and sulfuric acid instead of
light oil. Long-chain hydrocarbons out of a methane clathrate is nonsense; the
moon still needs a reactive fluid, and acid straight out of the ice is less so —
it stands in for the sulfurous compounds trapped in the matrix, with holmium as
a catalyst.

**Lubricant synthesis** takes sulfuric acid in place of the light oil that no
longer exists. Lithium grease is lithium hydroxide reacting with fatty acids, so
a reactive acid is a fair stand-in and lithium stays the key input.

**Superconductor synthesis** likewise swaps light oil for sulfuric acid, which
is a real processing chemical in YBCO superconductor synthesis.

**Hydrogen bomb fuel** gives the bomb a secondary that could actually fuse. The
fuel of a real thermonuclear weapon is lithium-6 deuteride — the primary's
neutrons breed tritium off the lithium in place, and it fuses with the deuterium
it's already bound to.

**Plastic from methane** gives methane a purpose. Otherwise it's pure waste —
nothing on Cerys consumes it — while coal is softbanned, so vanilla plastic has
to be imported or recovered via recycling. With K2 it's oxidative coupling using
K2's electrolysis oxygen; without it, steam reforming.

