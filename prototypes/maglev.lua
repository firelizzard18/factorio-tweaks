-- Maglev: locomotives that run off the electric network while they're on
-- electrified rail. See docs/maglev.md for the full design.
--
-- Nothing here powers a train directly. A hidden assembling machine draws from
-- the rail network and slowly crafts an "energy ball", one at a time. When a
-- ball is finished, control.lua destroys it and writes a "grid power" item into
-- the locomotive's burner. The ball is what the machine stalls on; the grid
-- power item is what actually burns. They are deliberately separate prototypes
-- so the burned item's fuel_value and multipliers can vary later (see the
-- brownout ladder in docs/maglev.md) without touching the assembler's accounting.
--
-- All of this is placed and wired by control.lua; none of it is craftable,
-- buildable, or selectable.
--
-- The prototypes are defined at load. `install` is the part that has to wait for
-- data-final-fixes.lua, because it edits se-space-trains' locomotive and sizes
-- the energy budget from what that locomotive actually burns.

local maglev = {}

local apply
local watts

-- Startup setting gating the whole feature. Off, none of the prototypes below
-- are added and `install` leaves se-space-trains' locomotive alone, so nothing
-- can draw from the network or burn grid power. scripts/maglev.lua reads the
-- same setting.
local enabled = settings.startup["ethan-maglev"].value

-- Startup setting. Off, everything below is invisible and unselectable. On, the
-- collector and its pole render and the copper wire to the rail network draws,
-- so you can see which network a train is actually attached to.
local debug_visible = settings.startup["ethan-maglev-debug-visible"].value

-- The unit of collected energy. Never burned, never seen: it exists only so the
-- assembler has something to produce and something to stall on. stack_size = 1
-- is what makes it stall -- a machine whose output slot cannot hold another
-- craft stops drawing power.
--
-- It also cannot survive being taken out of the collector, which is what the
-- spoilage below is for. The recipe sets preserve_products_in_machine_output,
-- so the spoil timer doesn't run while the ball is waiting in the output slot;
-- it starts the moment anything pulls the ball out, and with no spoil_result
-- the ball simply vanishes a second later. Same mechanism as biter eggs not
-- ageing inside the spawner that laid them.
local ball = {
  type = "item",
  name = "ethan-maglev-energy-ball",
  -- Temp look: borrow the accumulator icon. Only ever visible in a debug view.
  icon = "__base__/graphics/icons/accumulator.png",
  icon_size = 64,
  stack_size = 1,
  hidden = true,
  hidden_in_factoriopedia = true,
  -- Item weight is normally derived from the recipe's ingredients, and this
  -- recipe has none -- which works out to a weight of nearly nothing and a
  -- rocket capacity of 10k. One tonne is the default rocket lift weight, so
  -- this reads as too heavy to lift.
  weight = 10000000,
  -- Quality would otherwise give it a self-recycling recipe.
  auto_recycle = false,
  -- No spoil_result: the ball is destroyed rather than turned into anything.
  -- Long enough to read as deliberate rather than as a flicker.
  spoil_ticks = 10,
}

-- What actually burns in the locomotive. Written straight into
-- burner.currently_burning by control.lua; it is never put in the fuel
-- inventory, so nothing can extract it and there's no ordering fight with the
-- engine over whether to burn batteries first.
--
-- fuel_value is the cap on remaining_burning_fuel, so it *is* the buffer depth,
-- and the budget sets it. control.lua adds exactly one quantum per ball rather
-- than topping up to full, so energy in equals energy out however deep it is.
local grid_power = {
  type = "item",
  name = "ethan-grid-power",
  icon = "__base__/graphics/icons/accumulator.png",
  icon_size = 64,
  stack_size = 1,
  hidden = true,
  hidden_in_factoriopedia = true,
  weight = 10000000,
  auto_recycle = false,

  fuel_category = "ethan-grid-power",
  -- Neutral for now: grid power drives the train exactly as well as whatever
  -- it replaced. These are the knobs for making maglev feel different, and the
  -- per-rung knobs if the brownout ladder ever gets built.
  fuel_acceleration_multiplier = 1,
  fuel_top_speed_multiplier = 1,
  -- The pollution was already emitted by whatever generated the electricity.
  fuel_emissions_multiplier = 0,
}

local fuel_category = {
  type = "fuel-category",
  name = "ethan-grid-power",
}

local recipe_category = {
  type = "recipe-category",
  name = "ethan-maglev-collection",
}

-- No ingredients: the "ingredient" is the electricity the collector draws while
-- crafting. allow_productivity/allow_quality are off so nothing can mint free
-- energy or a better-than-normal ball.
local recipe = {
  type = "recipe",
  name = "ethan-maglev-energy-ball",
  categories = { "ethan-maglev-collection" },
  enabled = true,
  hidden = true,
  hidden_in_factoriopedia = true,
  hide_from_player_crafting = true,
  allow_as_intermediate = false,
  allow_decomposition = false,
  allow_productivity = false,
  allow_quality = false,
  -- Space Age would otherwise generate a recycling recipe for the ball. It has
  -- no ingredients so recycling it yields nothing, but the recipe has no reason
  -- to exist.
  auto_recycle = false,
  -- Freezes the ball's spoil timer for as long as it sits in the collector's
  -- output. Without this the ball would rot in place, the collector would
  -- unblock, and a parked train would draw power forever.
  preserve_products_in_machine_output = true,
  ingredients = {},
  results = { { type = "item", name = "ethan-maglev-energy-ball", amount = 1 } },
}

-- One per locomotive, parked at the locomotive's position at creation and never
-- moved. It joins an electric network through the supply pole below, which
-- control.lua re-wires to whichever rail pole the train is currently over.
--
-- energy_usage x craft time == the ball's worth of energy, so energy in equals
-- energy out and the electric statistics read as true consumption. Both are set
-- by the budget; the value here is a placeholder that never survives load,
-- present only because the field is mandatory.
local collector = {
  type = "assembling-machine",
  name = "ethan-maglev-collector",
  flags = {
    "not-on-map",
    "placeable-off-grid",
    "not-blueprintable",
    "not-deconstructable",
    "not-flammable",
    "no-automated-item-removal",
    "no-automated-item-insertion",
  },
  minable = nil,
  max_health = 100,
  create_ghost_on_death = false,
  alert_when_damaged = false,
  allow_copy_paste = false,
  -- Biters pick targets from the military-target list, which an empty collision
  -- mask does not remove an entity from. control.lua also clears destructible,
  -- but there's no reason to be on the list in the first place.
  is_military_target = false,
  allow_run_time_change_of_is_military_target = false,

  -- Supply-area coverage is decided by collision box, so this must not be nil
  -- or the machine may never register as covered by the pole. The empty mask
  -- means it still collides with nothing.
  collision_box = { { -0.2, -0.2 }, { 0.2, 0.2 } },
  collision_mask = { layers = {}, not_colliding_with_itself = true },

  crafting_categories = { "ethan-maglev-collection" },
  crafting_speed = 1,
  fixed_recipe = "ethan-maglev-energy-ball",
  ingredient_count = 0,
  -- No modules, and no effects even if something tries: productivity here would
  -- be energy out of nothing.
  module_slots = 0,
  allowed_effects = {},

  energy_usage = "1W",
  energy_source = {
    type = "electric",
    usage_priority = "secondary-input",
    -- A stalled collector must cost exactly nothing -- that's what makes a
    -- parked train draw zero power with no idle check anywhere.
    drain = "0W",
  },

  impact_category = "metal",
}

-- One per locomotive, co-located with its collector. This is the entity that
-- carries network membership: control.lua attaches a script-origin copper wire
-- from here to the hidden pole on the rail the train is currently over, and
-- script wires ignore maximum_wire_distance, so membership follows the wire
-- rather than the pole's position.
local supply_pole = table.deepcopy(data.raw["electric-pole"]["small-electric-pole"])
supply_pole.name = "ethan-maglev-collector-pole"
supply_pole.flags = {
  "not-on-map",
  "placeable-off-grid",
  "not-blueprintable",
  "not-deconstructable",
}
supply_pole.minable = nil
supply_pole.collision_box = nil
supply_pole.collision_mask = { layers = {}, not_colliding_with_itself = true }
-- Exactly the one tile it sits on: its own collector and nothing else. In
-- particular not the player's machines, if a train happens to park over them.
supply_pole.supply_area_distance = 0.5
supply_pole.draw_circuit_wires = false
-- Nothing may reach this pole on its own. Otherwise a player pole built beside
-- a parked pair auto-connects to it and the train draws from that network for
-- ever, wherever it goes. control.lua's own wires pass reach_check = false, so
-- they are unaffected.
supply_pole.maximum_wire_distance = 0

-- Purely a compatibility hack. Nothing in this mod ever places the collector
-- from an item -- control.lua creates it directly -- and Factorio is perfectly
-- happy with a crafting machine that no item places. Some mods are not: they
-- build an entity->item map by walking items and following place_result, then
-- iterate crafting machines assuming every one has an entry, and crash on nil
-- for ours. Factory Planner and factoriolab-export both do this. A hidden
-- placer item gives them something to find; it is not craftable, not
-- obtainable, and not used by anything here.
local collector_placer = {
  type = "item",
  name = "ethan-maglev-collector",
  icon = "__base__/graphics/icons/assembling-machine-1.png",
  icon_size = 64,
  stack_size = 1,
  hidden = true,
  hidden_in_factoriopedia = true,
  auto_recycle = false,
  place_result = "ethan-maglev-collector",
}

if debug_visible then
  -- Temp look: the collector borrows its own icon as a one-frame animation,
  -- sized to roughly the tile it occupies. The pole keeps the vanilla
  -- small-electric-pole sprite, selection box, supply-area overlay and copper
  -- wires it was deep-copied from, so there is nothing to restore.
  collector.icon = "__base__/graphics/icons/assembling-machine-1.png"
  collector.icon_size = 64
  collector.graphics_set = {
    animation = {
      filename = "__base__/graphics/icons/assembling-machine-1.png",
      width = 64,
      height = 64,
      frame_count = 1,
      scale = 0.5,
    },
  }
  collector.selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } }
  collector.selectable_in_game = true
  collector.hidden = false
  collector.hidden_in_factoriopedia = false
  -- Alt-mode shows the recipe and the ball sitting in the output slot, which is
  -- the whole state machine at a glance.
  collector.show_recipe_icon = true
  collector.show_recipe_icon_on_map = true

  supply_pole.icon = "__base__/graphics/icons/small-electric-pole.png"
  supply_pole.icon_size = 64
  supply_pole.selectable_in_game = true
  supply_pole.hidden = false
  supply_pole.hidden_in_factoriopedia = false
else
  -- No graphics_set at all: the collector never renders.
  collector.icon = "__core__/graphics/empty.png"
  collector.icon_size = 1
  collector.selection_box = nil
  collector.selectable_in_game = false
  collector.hidden = true
  collector.hidden_in_factoriopedia = true
  collector.show_recipe_icon = false
  collector.show_recipe_icon_on_map = false
  -- Otherwise every locomotive tows a floating energy-ball icon in alt-mode.
  table.insert(collector.flags, "hide-alt-info")

  supply_pole.icon = "__core__/graphics/empty.png"
  supply_pole.icon_size = 1
  supply_pole.selectable_in_game = false
  supply_pole.hidden = true
  supply_pole.hidden_in_factoriopedia = true
  supply_pole.pictures = {
    layers = {
      {
        filename = "__core__/graphics/empty.png",
        priority = "high",
        width = 1,
        height = 1,
        direction_count = 1,
      },
    },
  }
  -- The vanilla pole has one connection point per sprite direction; our
  -- replacement picture has a single direction, and the engine requires the
  -- two counts to match.
  supply_pole.connection_points = { supply_pole.connection_points[1] }
  -- Without this you get a copper wire stretched from every parked pole to
  -- wherever its train currently is.
  supply_pole.draw_copper_wires = false
  supply_pole.water_reflection = nil
  supply_pole.integration_patch = nil
  supply_pole.radius_visualisation_picture = nil
end

if enabled then
  data:extend({
    ball,
    grid_power,
    fuel_category,
    recipe_category,
    recipe,
    collector,
    collector_placer,
    supply_pole,
  })
end

-- Everything that has to happen to se-space-trains' locomotive once its
-- prototype is final: teach it to burn grid power, dress the collector up as the
-- locomotive it serves, and size the budget to what it actually burns.
--
-- Called from data-final-fixes.lua so the edits land after anything else that
-- touches the locomotive -- notably Moshine, which rewrites a good deal of
-- se-space-trains -- and so the power figure below is the one the game will
-- actually use.
function maglev.install()
  if not enabled then
    return
  end

  local locomotive = data.raw.locomotive["space-locomotive"]
  if not (locomotive and locomotive.energy_source.type == "burner") then
    return
  end

  local burner = locomotive.energy_source

  -- Teach it to burn grid power on top of the battery packs it already burns.
  -- Nothing else gets this: an ordinary locomotive has no collector, so a fuel
  -- category it could never be given any of would be pure noise. An unset
  -- fuel_categories means the burner default, which is "chemical".
  burner.fuel_categories = burner.fuel_categories or { "chemical" }
  table.insert(burner.fuel_categories, data.raw.item["ethan-grid-power"].fuel_category)

  -- The collector is the entity the electric network's consumption breakdown
  -- attributes maglev draw to, and "assembling machine" there tells the player
  -- nothing. Wear the locomotive's icon so the draw reads as the trains it
  -- powers. Both fields are assigned so whichever form the locomotive doesn't
  -- use is cleared rather than left over from the placeholder.
  local built = data.raw["assembling-machine"]["ethan-maglev-collector"]
  built.icon = locomotive.icon
  built.icons = locomotive.icons
  built.icon_size = locomotive.icon_size

  -- Debug mode renders the collector as a one-frame animation of its own icon,
  -- so that follows along. Scaled to half a tile whatever the source size is.
  if built.graphics_set and locomotive.icon then
    local size = locomotive.icon_size or 64
    built.graphics_set.animation = {
      filename = locomotive.icon,
      width = size,
      height = size,
      frame_count = 1,
      scale = 32 / size,
    }
  end

  -- Size the collector to what this locomotive actually burns. max_power is the
  -- useful power at the wheels; the burner consumes that divided by its
  -- effectivity, and the collector has to cover the consumption, not the output.
  -- Measured at 4.21 MW against a stated 4 MW, so the effectivity term is worth
  -- 5% -- skipping it would leave every maglev permanently a little short.
  apply(watts(locomotive.max_power) / (burner.effectivity or 1) * maglev.headroom)
end

-- Everything about how much power a maglev locomotive gets is three coupled
-- numbers: how hard the collector draws, how long a ball takes to craft, and how
-- deep the locomotive's buffer is. They have to move together, so nothing sets
-- them individually -- `apply` sets all three from a single wattage.

-- Ticks the collector spends on one ball. This is the granularity knob: the
-- locomotive is powered in bursts one ball long, so a big slug once a second
-- makes the train visibly surge, while small frequent ones average out into
-- smooth thrust. The transfer sweep in scripts/maglev.lua runs at this rate.
local craft_ticks = 10

-- How many balls deep the locomotive's buffer is. More than one so a transfer
-- never arrives to find the buffer already empty -- an empty buffer means the
-- engine reaches into the fuel slot for a battery, and the transfer logic won't
-- displace one of those once it's lit.
--
-- scripts/maglev.lua divides the fuel item's fuel_value by this to recover the
-- quantum, so the two have to agree.
local buffer_quanta = 3

-- Supply a little more than the locomotive can burn. Over-supply is free: the
-- buffer fills, the transfer guard refuses to top it up, the collector stalls on
-- its finished ball and draws nothing. Average draw still settles at exactly
-- what the train burns, so this buys recovery from a hiccup and costs no energy.
maglev.headroom = 1.1

-- What fraction of the energy drawn from the rail network reaches the
-- locomotive. Unlike headroom, this is not free: the collector draws more per
-- ball while the ball still carries the same energy, so the loss shows up in the
-- network's consumption whatever the duty cycle.
--
-- This is the delivery loss only, and it compounds with the locomotive burner's
-- own 95%: 0.9 * 0.95 puts grid-to-wheel at 85.5%, the low end of a real 750V DC
-- third rail, where distribution loss runs 5-15% because moving megawatts at
-- that voltage means thousands of amps. The engine's 95% is paid by batteries
-- too, so what maglev actually costs over hauling them is this 10%: you pay for
-- pushing the power down the rail instead of carrying it aboard.
local efficiency = 0.9

-- What a vanilla locomotive burns, used when there's no maglev locomotive to
-- measure. Nothing can burn grid power in that case, so it only has to be sane.
local fallback_watts = 600000

-- Size the collector, the recipe and the fuel item to deliver `power` watts
-- continuously. Called after the prototypes exist, so it edits data.raw.
function apply(power)
  local craft_seconds = craft_ticks / 60
  local quantum = power * craft_seconds

  -- A machine's draw while crafting is its sustained supply, since it crafts
  -- continuously for as long as anything keeps taking the output. The delivered
  -- quantum is unchanged, so drawing `1/efficiency` of it is the loss.
  data.raw["assembling-machine"]["ethan-maglev-collector"].energy_usage =
    string.format("%.0fW", power / efficiency)
  data.raw["recipe"]["ethan-maglev-energy-ball"].energy_required = craft_seconds
  -- fuel_value is the cap on remaining_burning_fuel, so it is the buffer depth.
  local fuel = data.raw["item"]["ethan-grid-power"]
  fuel.fuel_value = string.format("%.0fJ", quantum * buffer_quanta)
  -- The engine has no per-item effectivity, so the only place the player can be
  -- told about the loss is the fuel item's own tooltip.
  fuel.localised_description = {
    "item-description.ethan-grid-power",
    string.format("%.0f", efficiency * 100),
  }
end

-- "4MW" -> 4000000. Factorio energy strings are a number, an optional SI prefix
-- and a unit; max_power is always in watts.
function watts(energy)
  local prefixes = { k = 1e3, M = 1e6, G = 1e9, T = 1e12, P = 1e15, E = 1e18 }
  local number, prefix = energy:match("^([%d%.]+)%s*(%a*)W$")
  if not number then
    error("maglev: cannot parse locomotive max_power '" .. tostring(energy) .. "'")
  end
  return tonumber(number) * (prefixes[prefix] or 1)
end

-- Sized for a vanilla locomotive. `install` re-sizes this from the maglev
-- locomotive's actual max_power once se-space-trains has loaded; this value only
-- survives when that mod isn't installed, in which case nothing can burn grid
-- power anyway.
if enabled then
  apply(fallback_watts)
end

return maglev
