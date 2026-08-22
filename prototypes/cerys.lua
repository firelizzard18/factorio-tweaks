-- Tweaks to Cerys: Moon of Fulgora. Recipe mutations run in final fixes so they
-- land after Cerys' own data-updates Krastorio 2 compat pass, which rewrites
-- several of these recipes.

local radiation_min = { property = "cerys-ambient-radiation", min = 400 }

local methane_chemistry, plastic_from_methane, hydrogen_bomb_fuel, rhu_heaters, heaviest_rocket_lift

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
