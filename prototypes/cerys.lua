-- Tweaks to Cerys: Moon of Fulgora. Recipe mutations run in final fixes so they
-- land after Cerys' own data-updates Krastorio 2 compat pass, which rewrites
-- several of these recipes.

local radiation_min = { property = "cerys-ambient-radiation", min = 400 }

local heaviest_rocket_lift

local function install()
  if not mods["Cerys-Moon-of-Fulgora"] then
    return
  end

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
  dissociation.localised_description = { "ltl-cerys.methane-ice-dissociation-description" }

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
  lubricant.localised_description = { "ltl-cerys.lubricant-synthesis-description" }
  data.raw.technology["cerys-lubricant-synthesis"].localised_description =
    { "ltl-cerys.lubricant-synthesis-technology-description" }

  if mods["Krastorio2"] then
    -- K2's steel recipe needs coke, which comes from wood, and Cerys has no
    -- wood. Electric arc furnace steelmaking is a real process that skips coke
    -- and takes carbon directly, which Cerys has from asteroids.
    data:extend({
      {
        type = "recipe",
        name = "cerys-eaf-steel",
        categories = { "electromagnetics", "smelting" },
        energy_required = 16,
        ingredients = {
          { type = "item", name = "carbon", amount = 1 },
          { type = "item", name = "iron-plate", amount = 10 },
        },
        results = {
          { type = "item", name = "steel-plate", amount = 5 },
        },
        surface_conditions = { radiation_min },
        enabled = true,
        allow_productivity = true,
      },
    })
  end

  local plastic_oxidant, plastic_route
  if mods["Krastorio2"] then
    plastic_oxidant, plastic_route = "kr-oxygen", "plastic-from-methane-oxidative"
  else
    plastic_oxidant, plastic_route = "steam", "plastic-from-methane-reforming"
  end

  data:extend({
    -- Methane is otherwise a pure waste product: nothing in Cerys consumes it
    -- but the science pack research trigger. Plastic is the obvious sink --
    -- coal is softbanned here, so the vanilla recipe can never run and plastic
    -- is a permanent import, including for the superconductor recipe below.
    -- With K2 that is oxidative coupling, since K2 gives oxygen from water
    -- electrolysis; without it, steam reforming by way of methanol.
    {
      type = "recipe",
      name = "cerys-plastic-from-methane",
      localised_description = { "ltl-cerys." .. plastic_route .. "-description" },
      categories = { "chemistry" },
      energy_required = 1,
      ingredients = {
        { type = "fluid", name = "methane", amount = 40 },
        { type = "fluid", name = plastic_oxidant, amount = 20 },
      },
      results = {
        { type = "item", name = "plastic-bar", amount = 2 },
      },
      surface_conditions = { radiation_min },
      enabled = true,
      allow_productivity = true,
    },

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

  -- The Fulgoran ruins are artifacts of Cerys: minable, so they can be moved
  -- around the moon, but they have no business anywhere else. Blocked at both
  -- ends -- the item cannot ride a rocket, and the entity cannot be placed off
  -- Cerys even if a stack gets there some other way.
  for _, name in pairs({ "cerys-fulgoran-teleporter", "cerys-fulgoran-cryogenic-plant" }) do
    data.raw.item[name].weight = heaviest_rocket_lift() + 1
    data.raw["assembling-machine"][name].surface_conditions = { radiation_min }
  end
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
