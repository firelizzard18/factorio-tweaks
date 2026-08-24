-- Tweaks to Cerys: Moon of Fulgora. Recipe mutations run in final fixes so they
-- land after Cerys' own data-updates Krastorio 2 compat pass, which rewrites
-- several of these recipes.

local radiation_min = { property = "cerys-ambient-radiation", min = 400 }

local methane_chemistry, plastic_from_methane, hydrogen_bomb_fuel, rhu_heaters, breeder_cells
local icon, cell_pictures, replace_icon, heaviest_rocket_lift

local function install()
  if not mods["Cerys-Moon-of-Fulgora"] then
    return
  end

  if settings.startup["ethan-cerys-methane-chemistry"].value then
    methane_chemistry()
  end

  if settings.startup["ethan-cerys-plastic-from-methane"].value then
    plastic_from_methane()
  end

  if settings.startup["ethan-cerys-hydrogen-bomb-fuel"].value then
    hydrogen_bomb_fuel()
  end

  if settings.startup["ethan-cerys-rhu-heaters"].value then
    rhu_heaters()
  end

  if settings.startup["ethan-cerys-breeder-cells"].value then
    breeder_cells()
  end

  -- The Fulgoran ruins are artifacts of Cerys: minable, so they can be moved
  -- around the moon, but they have no business anywhere else. Blocked at both
  -- ends -- the item cannot ride a rocket, and the entity cannot be placed off
  -- Cerys even if a stack gets there some other way.
  if settings.startup["ethan-cerys-ruins-are-local"].value then
    for _, name in pairs({
      "cerys-fulgoran-teleporter",
      "cerys-fulgoran-cryogenic-plant",
      "cerys-fulgoran-crusher",
    }) do
      data.raw.item[name].weight = heaviest_rocket_lift() + 1
      data.raw["assembling-machine"][name].surface_conditions = { radiation_min }
    end
  end
end

-- Taking light oil out of dissociation is what forces the other two edits here,
-- so all three are one switch.
function methane_chemistry()
  -- Light oil out of a methane clathrate is implausible: dissociating one gives
  -- back methane and water, not long-chain hydrocarbons, and the water is
  -- already accounted for in the clathrate structure. Sulfuric acid stands in
  -- for the sulfurous compounds trapped in the ice matrix, with the holmium as
  -- the contact-process catalyst turning SO2 into H2SO4.
  local dissociation = data.raw.recipe["methane-ice-dissociation"]
  dissociation.ingredients = {
    { type = "item", name = "methane-ice", amount = 1000 },
    { type = "item", name = "holmium-plate", amount = 1 },
  }
  dissociation.results = {
    { type = "fluid", name = "sulfuric-acid", amount = 1000 },
    { type = "fluid", name = "methane", amount = 2000 },
  }
  dissociation.localised_description = { "ethan-cerys.methane-ice-dissociation-description" }

  -- Light oil is gone, so lubricant synthesis needs a new fluid. Lithium grease
  -- is really lithium hydroxide reacting with fatty acids, so sulfuric acid as
  -- the reactive fluid is a fair approximation and keeps lithium as the key
  -- input.
  local lubricant = data.raw.recipe["cerys-lubricant-synthesis"]
  for _, ingredient in pairs(lubricant.ingredients) do
    if ingredient.name == "light-oil" then
      ingredient.type = "fluid"
      ingredient.name = "sulfuric-acid"
    end
  end
  -- Cerys' own description talks about condensing hydrocarbons.
  lubricant.localised_description = { "ethan-cerys.lubricant-synthesis-description" }
  data.raw.technology["cerys-lubricant-synthesis"].localised_description =
    { "ethan-cerys.lubricant-synthesis-technology-description" }

  data:extend({
    -- The vanilla superconductor recipe takes light oil, which no longer exists
    -- here. Sulfuric acid is a real processing chemical in YBCO superconductor
    -- synthesis.
    {
      type = "recipe",
      name = "cerys-superconductor",
      categories = { "fulgoran-cryogenics" },
      energy_required = 5,
      ingredients = {
        { type = "item", name = "copper-plate", amount = 1 },
        { type = "item", name = "plastic-bar", amount = 1 },
        { type = "item", name = "holmium-plate", amount = 1 },
        { type = "fluid", name = "sulfuric-acid", amount = 20 },
      },
      results = {
        { type = "item", name = "superconductor", amount = 1 },
      },
      surface_conditions = { radiation_min },
      enabled = true,
      allow_productivity = true,
    },
  })
end

-- Methane is otherwise a pure waste product: nothing in Cerys consumes it but
-- the science pack research trigger. Plastic is the obvious sink -- coal is
-- softbanned here, so the vanilla recipe can never run and plastic is a
-- permanent import. With K2 that is oxidative coupling, since K2 gives oxygen
-- from water electrolysis; without it, steam reforming by way of methanol.
--
-- Independent of the chemistry above: methane comes out of dissociation either
-- way, so this recipe works whether or not that rewrite is on.
function plastic_from_methane()
  local oxidant, route
  if mods["Krastorio2"] then
    oxidant, route = "kr-oxygen", "plastic-from-methane-oxidative"
  else
    oxidant, route = "steam", "plastic-from-methane-reforming"
  end

  data:extend({
    {
      type = "recipe",
      name = "cerys-plastic-from-methane",
      localised_description = { "ethan-cerys." .. route .. "-description" },
      categories = { "chemistry" },
      energy_required = 1,
      ingredients = {
        { type = "fluid", name = "methane", amount = 40 },
        { type = "fluid", name = oxidant, amount = 20 },
      },
      results = {
        { type = "item", name = "plastic-bar", amount = 2 },
      },
      surface_conditions = { radiation_min },
      enabled = true,
      allow_productivity = true,
    },
  })
end

-- A thermonuclear weapon's fusion fuel is lithium-6 deuteride: the fission
-- primary's neutrons breed tritium off the lithium in place, and it fuses with
-- the deuterium it is already bound to. Nothing about that works with ordinary
-- hydrogen, which is what Cerys' own Krastorio 2 compat pass puts in the recipe.
-- Lithium comes off the icebergs here, and K2's heavy water is the deuterium.
-- Without K2 there is no deuterium source in the game, so lithium goes in alone.
function hydrogen_bomb_fuel()
  local bomb = data.raw.recipe["cerys-hydrogen-bomb"]

  local ingredients = {}
  for _, ingredient in pairs(bomb.ingredients) do
    if not (ingredient.type == "fluid" and ingredient.name == "kr-hydrogen") then
      table.insert(ingredients, ingredient)
    end
  end
  table.insert(ingredients, { type = "item", name = "lithium-plate", amount = 50 })

  if mods["Krastorio2"] then
    table.insert(ingredients, { type = "fluid", name = "kr-heavy-water", amount = 50 })
    bomb.localised_description = { "ethan-cerys.hydrogen-bomb-deuteride-description" }
  else
    bomb.localised_description = { "ethan-cerys.hydrogen-bomb-lithium-description" }
  end

  bomb.ingredients = ingredients
end

-- Cerys' radiative heater asks for plutonium-238 to build and then burns
-- ordinary chemical fuel, which is the wrong way round for something shaped
-- like a radioisotope heater unit: the plutonium is the heat source, not a
-- construction material. So the Pu-238 comes out of the recipe and becomes the
-- fuel, and the heater stops accepting anything else.
function rhu_heaters()
  -- A category of its own, because Cerys' "chemical-or-radiative" has solid fuel
  -- in it and the whole point is that the heater cannot burn solid fuel.
  data:extend({
    {
      type = "fuel-category",
      name = "ethan-radioisotope",
    },
  })

  -- 1 GJ is a little under thirteen minutes in a heater at 1300kW, so one
  -- centrifuge running mixed oxide waste feeds about thirty of them.
  local plutonium = data.raw.item["plutonium-238"]
  plutonium.fuel_category = "ethan-radioisotope"
  plutonium.fuel_value = "1GJ"
  plutonium.fuel_emissions_multiplier = 0

  -- Nothing is burning, so no pollution, and one slot because there is no reason
  -- to buffer two of these.
  local heater = data.raw.reactor["cerys-radiative-heater"]
  heater.energy_source.fuel_categories = { "ethan-radioisotope" }
  heater.energy_source.fuel_inventory_size = 1
  heater.energy_source.emissions_per_minute = { pollution = 0 }

  -- Heat pipes in place of the plutonium: the heater emits heat and nothing
  -- else, so it is a radioisotope heater unit, not a generator -- a plutonium
  -- slug strapped to a radiator, with the pipes as the path between them.
  local recipe = data.raw.recipe["cerys-radiative-heater"]
  for _, ingredient in pairs(recipe.ingredients) do
    if ingredient.name == "plutonium-238" then
      ingredient.name = "heat-pipe"
      ingredient.amount = 20
    end
  end

  -- Nothing left in the recipe needs Cerys' ambient radiation, so the heater can
  -- be built anywhere. The plutonium it runs on still has to come from here.
  recipe.surface_conditions = nil
end

-- Cerys' only source of plutonium is solar wind transmuting uranium-238 on
-- belts, which is a fixed trickle: it scales with exposed surface area, not with
-- the factory. That leaves the mixed oxide loop permanently short, because it is
-- deliberately plutonium-negative. This adds the other half of a real fuel cycle
-- -- a breeder cell -- so plutonium can be manufactured instead of harvested.
--
-- Both cells reprocess into the same waste solution, and the centrifuge that
-- takes it always returns 2 plutonium-238 and 5 plutonium-239 per 50. Gross
-- recovery is therefore fixed at 2:5 no matter which cell produced the solution,
-- so the net ratio is set entirely by what each cell consumes:
--
--   mixed oxide  eats 10 Pu-239, no Pu-238  ->  net +0.8 Pu-238, -8 Pu-239
--   breeder      eats  3 Pu-239, 2 Pu-238   ->  net    0 Pu-238, +2 Pu-239
--
-- Running x breeder cells against y mixed oxide cells nets 2x-8y plutonium-239
-- and 0.8y plutonium-238, so the mix swings from all plutonium-239 at y=0 to all
-- plutonium-238 at y=x/4, and past that the plutonium-239 stock drains. Neither
-- cell is skippable: radioisotope heaters want plutonium-238, which only the
-- mixed oxide cell makes, and that cell only runs on plutonium-239, which only
-- the breeder makes.
function breeder_cells()
  local nitric_acid = mods["Krastorio2"] and "kr-nitric-acid" or "nitric-acid"
  local mixed_oxide_cell = data.raw.item["mixed-oxide-fuel-cell"]

  -- Cerys' nuclear line is entirely cool-toned and the mixed oxide cell is the
  -- green of it, so the breeder line takes the blue that plutonium already wears
  -- and the two spent cells trade places: the mixed oxide cell goes green and
  -- dark, the breeder cell goes blue and bright. That is the right way round for
  -- what they are. A spent mixed oxide cell is burnt down and mostly fission
  -- products, while a spent blanket is loaded with the plutonium it just bred and
  -- is far hotter coming out than going in.
  replace_icon("depleted-mixed-oxide-fuel-cell")

  -- Vanilla's fusion cell is the same bright cyan the irradiated breeder cell now
  -- uses, and both are cells. Purple is unclaimed and keeps fusion legible as its
  -- own thing rather than a fourth member of the fission line.
  replace_icon("fusion-power-cell")

  -- Its own fuel category, so the blanket can only go where a blanket belongs.
  -- The category is what enforces this: a reactor refuses insertion of fuel
  -- outside its categories, and nothing but the two plutonium reactors takes
  -- this one.
  data:extend({
    {
      type = "fuel-category",
      name = "ethan-breeder-blanket",
    },
  })

  for _, reactor in ipairs({ "cerys-mixed-oxide-reactor", "cerys-fulgoran-reactor" }) do
    table.insert(data.raw.reactor[reactor].energy_source.fuel_categories, "ethan-breeder-blanket")
  end

  data:extend({
    {
      type = "item",
      name = "ethan-plutonium-breeder-cell",
      icon = icon("plutonium-breeder-cell"),
      icon_size = 64,
      -- icon is the inventory sprite; pictures is what gets drawn when the item
      -- is lying on the ground or riding a belt. They are separate sprites, and
      -- only pictures can carry a light layer, so the dark-to-bright read has to
      -- be built twice: once baked into the icons, once here. Nothing luminous on
      -- this one -- a fresh blanket is unenriched uranium, which is about as
      -- radioactive as a countertop.
      pictures = cell_pictures("plutonium-breeder-cell"),
      subgroup = "plutonium-processing",
      order = "b-f",
      inventory_move_sound = mixed_oxide_cell.inventory_move_sound,
      pick_sound = mixed_oxide_cell.pick_sound,
      drop_sound = mixed_oxide_cell.drop_sound,
      fuel_category = "ethan-breeder-blanket",
      burnt_result = "ethan-irradiated-plutonium-breeder-cell",
      -- The mixed oxide cell destroys 12.8 of its 20 heavy metal items for 96GJ,
      -- or 7.5GJ an item. This one destroys 5 of 23, so 37.5GJ at the same rate.
      -- Fission energy tracks mass fissioned, and a blanket assembly fissions
      -- very little of what is loaded into it -- that is what makes it a
      -- blanket. The cost is throughput: 1.67 solution per GJ against mixed
      -- oxide's 0.21, so eight times the reprocessing for the same power.
      fuel_value = "37.5GJ",
      stack_size = 50,
      default_import_location = "cerys",
      weight = 100 * 1000,
    },
    {
      type = "item",
      name = "ethan-irradiated-plutonium-breeder-cell",
      icon = icon("irradiated-plutonium-breeder-cell"),
      icon_size = 64,
      -- This one glows on the belt, which is the inversion of the mixed oxide
      -- cell: that one arrives lit and leaves dark, this one arrives dark and
      -- leaves lit. Blue, because that is the plutonium it is now full of.
      pictures = cell_pictures("irradiated-plutonium-breeder-cell", { r = 0.35, g = 0.75, b = 1 }),
      subgroup = "plutonium-processing",
      order = "b-g",
      inventory_move_sound = mixed_oxide_cell.inventory_move_sound,
      pick_sound = mixed_oxide_cell.pick_sound,
      drop_sound = mixed_oxide_cell.drop_sound,
      stack_size = 50,
      default_import_location = "cerys",
      weight = 100 * 1000,
    },
  })

  -- A fast breeder is a small fissile driver inside a large fertile blanket. The
  -- uranium-235 and plutonium-239 are the driver; the sixteen uranium-238 are the
  -- blanket. Of the six uranium-238 consumed, five capture a neutron and become
  -- plutonium-239 and one fast-fissions, for five fissions total against four
  -- fissile atoms destroyed -- a breeding ratio of 1.25, which is where real fast
  -- breeders sit.
  --
  -- The plutonium-238 comes back out untouched. It is the startup neutron source:
  -- its alpha particles knock neutrons loose to give the instrumentation
  -- something to read while the assembly is still subcritical. It does burn out
  -- under flux, but uranium-235 breeds it back by way of neptunium-237, and in
  -- real fuel that second term wins -- plutonium-238 accumulates with burnup.
  -- Calling the two equal is the conservative reading. What it costs the player
  -- is inventory: two per cell in flight, so the breeder fleet cannot grow past
  -- the seed stock the mixed oxide loop has banked.
  data:extend({
    {
      type = "recipe",
      name = "ethan-plutonium-breeder-cell",
      categories = { "crafting" },
      always_show_made_in = true,
      energy_required = 10,
      enabled = false,
      auto_recycle = false,
      ingredients = {
        { type = "item", name = "steel-plate", amount = 5 },
        { type = "item", name = "uranium-235", amount = 2 },
        { type = "item", name = "uranium-238", amount = 16 },
        { type = "item", name = "plutonium-238", amount = 2 },
        { type = "item", name = "plutonium-239", amount = 3 },
      },
      results = { { type = "item", name = "ethan-plutonium-breeder-cell", amount = 1 } },
      -- Productivity here would mint heavy metal out of nothing, which is the one
      -- thing the whole cycle is balanced against. Cerys blocks it on the mixed
      -- oxide cell for the same reason.
      allow_productivity = false,
    },

    -- Same PUREX dissolution as the mixed oxide cell and the same waste solution
    -- out, only more of it: this cell discharges 18 of its 23 heavy metal items
    -- rather than 7.2 of 20, and solution carries a fixed 0.36 items per unit.
    {
      type = "recipe",
      name = "ethan-plutonium-breeder-cell-reprocessing",
      categories = { "chemistry" },
      always_show_made_in = true,
      energy_required = 25,
      enabled = false,
      auto_recycle = false,
      ingredients = {
        { type = "item", name = "ethan-irradiated-plutonium-breeder-cell", amount = 1 },
        { type = "fluid", name = nitric_acid, amount = 50 },
      },
      results = {
        { type = "fluid", name = "mixed-oxide-waste-solution", amount = 50 },
      },
      subgroup = "plutonium-processing",
      order = "c-d",
      crafting_machine_tint = data.raw.recipe["mixed-oxide-cell-reprocessing"].crafting_machine_tint,
      allow_decomposition = false,
      allow_productivity = true,
    },
  })

  -- Triggered by producing plutonium-238, whose only source is centrifuging
  -- mixed oxide waste solution. Reaching 100 of it means the whole loop is
  -- already built and has been running a while -- 100 plutonium-238 is 2500
  -- solution is 125 spent cells -- which is exactly the point at which the
  -- plutonium-negative loop has had time to make its shortage felt. No science
  -- cost could express that, and the trigger item is the one the breeder cell
  -- itself is built from.
  data:extend({
    {
      type = "technology",
      name = "ethan-cerys-plutonium-breeding",
      icon = icon("irradiated-plutonium-breeder-cell"),
      icon_size = 64,
      effects = {
        { type = "unlock-recipe", recipe = "ethan-plutonium-breeder-cell" },
        { type = "unlock-recipe", recipe = "ethan-plutonium-breeder-cell-reprocessing" },
      },
      -- Redundant against the trigger, which cannot fire before reprocessing is
      -- researched, but it puts the technology where it belongs in the tree.
      prerequisites = { "cerys-mixed-oxide-waste-reprocessing" },
      research_trigger = {
        type = "craft-item",
        item = "plutonium-238",
        count = 100,
      },
      allows_productivity = false,
    },
  })
end

-- Icons of this mod's own, all of which are 64px with the four mipmap levels
-- Factorio infers from the file being 120 wide.
function icon(name)
  return "__ethans-tweaks__/graphics/icons/cerys/" .. name .. ".png"
end

-- The on-belt and on-ground sprite for a fuel cell. A glow tint adds the light
-- layer that makes the cell luminous in the dark, reusing the vanilla fuel cell
-- mask: it is a white shape, so tinting it is enough to recolor the glow without
-- an image of our own. Omit the tint and the cell is inert.
function cell_pictures(name, glow)
  local layers = {
    { filename = icon(name), size = 64, scale = 0.5, mipmap_count = 4 },
  }

  if glow then
    table.insert(layers, {
      filename = "__base__/graphics/icons/uranium-fuel-cell-light.png",
      size = 64,
      scale = 0.5,
      draw_as_light = true,
      tint = glow,
    })
  end

  return { layers = layers }
end

-- Points an existing item at one of those icons. Clears icons as well as icon,
-- since a layered definition would win over the single one and leave the item
-- looking untouched. Silent when the item isn't there: the fusion cell is Space
-- Age's, and Cerys does not require it.
function replace_icon(name)
  local item = data.raw.item[name]
  if not item then
    return
  end

  item.icon = icon(name)
  item.icon_size = 64
  item.icons = nil
end

-- A rocket refuses cargo heavier than the silo's lift weight, so one gram over
-- the heaviest silo in the game is the weight nothing can carry. Silos may set
-- their own; the utility constant is the fallback for those that don't.
function heaviest_rocket_lift()
  local heaviest = data.raw["utility-constants"].default.default_rocket_lift_weight
  for _, silo in pairs(data.raw["rocket-silo"]) do
    if silo.lift_weight and silo.lift_weight > heaviest then
      heaviest = silo.lift_weight
    end
  end
  return heaviest
end

return { install = install }
