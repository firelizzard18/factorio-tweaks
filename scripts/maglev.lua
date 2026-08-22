-- Maglev: se-space-trains locomotives drawing from the electric network while
-- they're on electrified rail, and falling back to their battery packs when
-- they aren't. See docs/maglev.md for the design and for what it deliberately
-- doesn't do.
--
-- Each tracked locomotive owns a pair of hidden entities, parked on a tile of
-- their own and never moved again -- see park_position:
--
--   pole       ethan-maglev-collector-pole. Carries network membership. A
--              script-origin copper wire runs from here to the hidden pole on
--              whatever rail the train is currently over, and script wires skip
--              the reach check, so membership follows the wire rather than the
--              pole's position.
--   collector  ethan-maglev-collector. An assembling machine sitting in that
--              pole's one-tile supply area, slowly crafting energy balls out of
--              nothing but electricity.
--
--   storage.maglev[unit_number] = { locomotive, pole, collector, rail_pole }
--
-- Unlike scripts/arbiter.lua this keeps live LuaEntity references in storage
-- rather than rebuilding them from the map. It has to: the pairing between a
-- locomotive and its collector can't be re-derived, because the pair stays
-- behind while the train drives away.

local maglev = {}

-- se-space-trains' locomotive, which Moshine relabels "Maglev locomotive". It
-- is the only one that gets a collector -- data-final-fixes.lua only teaches
-- this one to burn grid power, so a collector on anything else would produce
-- balls nothing could burn.
maglev.locomotive_name = "space-locomotive"

-- Checked via active_mods rather than the prototype, because control.lua has to
-- know before it builds its event filters, and a filter naming a prototype that
-- doesn't exist is a load error.
-- Also gated on the startup setting: with it off, prototypes/maglev.lua adds
-- none of the entities this would try to place.
maglev.present = script.active_mods["se-space-trains"] ~= nil and settings.startup["ethan-maglev"].value

maglev.collector_name = "ethan-maglev-collector"
maglev.pole_name = "ethan-maglev-collector-pole"
maglev.fuel_name = "ethan-grid-power"

-- How many quanta deep the locomotive's buffer is. Set in prototypes/maglev.lua,
-- which sizes the fuel item's fuel_value as this many; the two have to agree or
-- the transfer hands over the wrong amount.
maglev.buffer_quanta = 3

-- Placed by minimalist-rails on its own rails: the surface variant and the
-- elevated one. A rail with neither is unelectrified -- vanilla rail, another
-- mod's rail -- which is what makes maglev only run on maglev track.
maglev.rail_pole_names = { "hidden-rail-pole", "hidden-rail-pole-invisible" }

-- Crossing from electrified to plain rail doesn't fire on_train_changed_state,
-- so rewiring can't be event-driven and has to be a periodic sweep.
maglev.sweep_interval = 60

-- Fuel transfer runs far more often than the sweep, at the rate the collector
-- finishes balls. A locomotive is only powered while it has fuel, so handing
-- over one big slug per second makes the train surge; the same energy in small
-- frequent instalments reads as smooth thrust. Kept in step with
-- prototypes/maglev.lua's craft_ticks.
maglev.deliver_interval = 10

-- Where pairs park. The pole's supply area is one tile, so two pairs sharing a
-- tile is a real bug and not a rare one: a pair stays where its locomotive was
-- built, and rail yards build locomotives on the same spot over and over. A
-- consumer covered by poles on two different networks joins one of them and
-- stays, so locomotive B's collector would quietly draw from locomotive A's rail
-- network. Instead every pair gets a tile of its own, keyed by unit_number, in a
-- corner of the surface nothing else will ever use.
--
-- The corner is inside the +-1,000,000 map limit with room for the collision and
-- supply-area boxes to stick out. Slots are two tiles apart so supply areas
-- cannot touch even though both entities are placeable-off-grid.
maglev.park_origin = { x = -999000, y = -999000 }
maglev.park_columns = 1024
maglev.park_spacing = 2

-- Startup setting: park pairs at their locomotive instead, so they can be looked
-- at without flying to the corner of the map. Carries the tile-sharing bug above.
local park_in_place = settings.startup["ethan-maglev-debug-park-in-place"].value

local create_pair, destroy_pair, park_position, attach, rail_pole_under, transfer
local energy_per_ball, buffer_capacity

function maglev.init()
  -- Turned off since the last load, the engine has already deleted every
  -- collector and pole along with their prototypes, so there is nothing to tear
  -- down -- only bookkeeping pointing at entities that no longer exist. Dropping
  -- the table wholesale is both the cleanup and the reset for turning it back on.
  if not maglev.present then
    storage.maglev = nil
    return
  end

  storage.maglev = storage.maglev or {}

  for unit_number, pair in pairs(storage.maglev) do
    if not pair.locomotive.valid then
      destroy_pair(pair)
      storage.maglev[unit_number] = nil
    end
  end

  -- Adopt locomotives with no pair yet: either the mod was just added to an
  -- existing save, or something built one without raising an event.
  for _, surface in pairs(game.surfaces) do
    for _, locomotive in pairs(surface.find_entities_filtered({ name = maglev.locomotive_name })) do
      if not storage.maglev[locomotive.unit_number] then
        storage.maglev[locomotive.unit_number] = create_pair(locomotive)
      end
    end
  end

  -- Anything on the map that nothing points at is a pair whose bookkeeping was
  -- lost. Nothing else will ever clean these up and they're invisible, so they
  -- would sit there drawing power for a train that no longer exists.
  local claimed = {}
  for _, pair in pairs(storage.maglev) do
    if pair.pole.valid then
      claimed[pair.pole.unit_number] = true
    end
    if pair.collector.valid then
      claimed[pair.collector.unit_number] = true
    end
  end

  for _, surface in pairs(game.surfaces) do
    local strays = surface.find_entities_filtered({ name = { maglev.collector_name, maglev.pole_name } })
    for _, entity in pairs(strays) do
      if not claimed[entity.unit_number] then
        entity.destroy()
      end
    end
  end
end

function maglev.on_built(entity)
  storage.maglev[entity.unit_number] = create_pair(entity)
end

function maglev.on_removed(entity)
  local pair = storage.maglev[entity.unit_number]
  if pair then
    destroy_pair(pair)
    storage.maglev[entity.unit_number] = nil
  end
end

-- The slow sweep: re-point each locomotive's wire at the rail it's currently
-- over, and do the bookkeeping that keeps the pairs honest.
--
-- Reaping invalid locomotives here as well as in on_removed is what covers the
-- destruction paths control.lua doesn't listen for -- script_raised_destroy,
-- another mod deleting a train -- at a cost of at most one interval.
function maglev.sweep()
  for unit_number, pair in pairs(storage.maglev) do
    if not pair.locomotive.valid then
      destroy_pair(pair)
      storage.maglev[unit_number] = nil
    elseif not (pair.pole.valid and pair.collector.valid) then
      -- Neither is minable, deconstructable or destructible, so this only
      -- happens if another mod deletes one. Start the pair over rather than
      -- stranding the locomotive on batteries for ever.
      destroy_pair(pair)
      storage.maglev[unit_number] = create_pair(pair.locomotive)
    else
      attach(pair, rail_pole_under(pair.locomotive))
    end
  end
end

-- The fast sweep: hand out whatever the collectors have finished. Skips broken
-- pairs silently and leaves them for maglev.sweep to repair, so the common path
-- is two validity checks and a couple of field reads per locomotive.
function maglev.deliver()
  for _, pair in pairs(storage.maglev) do
    if pair.locomotive.valid and pair.collector.valid then
      transfer(pair)
    end
  end
end

-- ---------------------------------------------------------------------------
-- The pair
-- ---------------------------------------------------------------------------

function create_pair(locomotive)
  local surface = locomotive.surface
  local position = park_position(locomotive)
  local force = locomotive.force

  -- Pole first: the collector joins its supply area on creation.
  local pole = surface.create_entity({
    name = maglev.pole_name,
    position = position,
    force = force,
    create_build_effect_smoke = false,
  })

  local collector = surface.create_entity({
    name = maglev.collector_name,
    position = position,
    force = force,
    create_build_effect_smoke = false,
  })

  -- Neither is minable or blueprintable, but a stray explosion shouldn't be
  -- able to strand a locomotive either.
  pole.destructible = false
  collector.destructible = false

  return { locomotive = locomotive, pole = pole, collector = collector }
end

function destroy_pair(pair)
  if pair.collector.valid then
    pair.collector.destroy()
  end
  if pair.pole.valid then
    pair.pole.destroy()
  end
end

-- The tile this locomotive's pair owns, centred so the pole's 0.5 supply area is
-- exactly that tile and nothing else. unit_numbers are unique and never reused,
-- so no two live pairs can be handed the same slot, and nothing has to be
-- allocated or freed.
--
-- The chunks out there are never generated. create_entity doesn't run mapgen --
-- the chunk exists only as a container -- and entity update lists aren't gated on
-- generation, so the pairs run normally. Nothing charts them either, so the map
-- view is unaffected. If a player ever does travel out there, mapgen runs around
-- the entities and the empty collision masks make water and cliffs irrelevant.
--
-- Space platforms are the exception: the surface is only as big as the platform,
-- so there is no far corner to park in.
function park_position(locomotive)
  if park_in_place or locomotive.surface.platform then
    return locomotive.position
  end

  local index = locomotive.unit_number - 1
  return {
    x = maglev.park_origin.x + (index % maglev.park_columns) * maglev.park_spacing + 0.5,
    y = maglev.park_origin.y + math.floor(index / maglev.park_columns) * maglev.park_spacing + 0.5,
  }
end

-- Point the locomotive's pole at the hidden pole on the rail under its train,
-- if that isn't already where it points. A nil rail pole means unelectrified
-- track, and the locomotive is cut loose to fall back on its batteries.
--
-- reach_check is false because the two poles are nowhere near each other -- the
-- collector never leaves its parking slot, which is usually most of a map away.
function attach(pair, rail_pole)
  -- The rail we were wired to may have been mined out from under us, which
  -- takes the wire with it.
  if pair.rail_pole and not pair.rail_pole.valid then
    pair.rail_pole = nil
  end
  if pair.rail_pole == rail_pole then
    return
  end

  local connector = pair.pole.get_wire_connector(defines.wire_connector_id.pole_copper, true)
  connector.disconnect_all(defines.wire_origin.script)
  if rail_pole then
    local target = rail_pole.get_wire_connector(defines.wire_connector_id.pole_copper, true)
    connector.connect_to(target, false, defines.wire_origin.script)
  end

  pair.rail_pole = rail_pole
end

function rail_pole_under(locomotive)
  local rail = locomotive.train.front_end.rail
  if not rail then
    return nil
  end

  -- minimalist-rails places its poles at exactly the rail's position.
  local poles = rail.surface.find_entities_filtered({
    position = rail.position,
    name = maglev.rail_pole_names,
  })
  return poles[1]
end

-- ---------------------------------------------------------------------------
-- Fuel transfer
-- ---------------------------------------------------------------------------

-- Hand one finished ball to the locomotive's burner, if there's one waiting and
-- the burner has room for a whole one.
--
-- The ball is destroyed rather than inserted into the fuel slot. Nothing
-- extractable ever exists, so players and inserters can't steal it, there's no
-- ordering fight with the engine over whether to burn batteries first, and a
-- locomotive doesn't have to finish a battery before switching over.
--
-- Requiring room for a *whole* quantum is what makes this self-regulating, and
-- what keeps the electric statistics honest. A parked locomotive stays topped
-- up, never takes the ball, so the collector's output stays blocked and it
-- draws nothing. A locomotive at half throttle only makes room every other
-- sweep, so it only draws half the power. No idle check, no speed check, no
-- train-state tracking, and never more joules burnt than joules collected.
function transfer(pair)
  local burner = pair.locomotive.burner
  local burning = burner.currently_burning

  -- docs/maglev.md's cheap alternative to stashing a partially burnt battery: never
  -- displace one. Costs up to one battery of delay before grid power engages
  -- after reaching electrified track, and destroys nothing.
  if burning and burning.name.name ~= maglev.fuel_name then
    return
  end

  local quantum = energy_per_ball()
  if burning and burner.remaining_burning_fuel + quantum > buffer_capacity() then
    return
  end

  local output = pair.collector.get_output_inventory()
  if output.is_empty() then
    return
  end
  output.clear()

  if burning then
    burner.remaining_burning_fuel = burner.remaining_burning_fuel + quantum
  else
    -- Writes to remaining_burning_fuel silently do nothing when nothing is
    -- burning, so currently_burning has to go first.
    burner.currently_burning = { name = maglev.fuel_name, quality = "normal" }
    burner.remaining_burning_fuel = quantum
  end
end

-- Joules one ball is worth to the locomotive. Deliberately not derived from the
-- collector's draw: the collector draws the quantum divided by the delivery
-- efficiency, and crediting that back would hand the locomotive the loss it is
-- supposed to be paying. The fuel item's fuel_value is the buffer -- that many
-- quanta deep -- so the quantum is what's left after dividing it out.
local quantum_joules

function energy_per_ball()
  if not quantum_joules then
    quantum_joules = buffer_capacity() / maglev.buffer_quanta
  end
  return quantum_joules
end

-- remaining_burning_fuel is clamped to the burning item's fuel_value, so that
-- value is the locomotive's buffer depth.
local capacity_joules

function buffer_capacity()
  if not capacity_joules then
    capacity_joules = prototypes.item[maglev.fuel_name].fuel_value
  end
  return capacity_joules
end

return maglev
