-- Tweaks to Krastorio 2. Runs in final fixes so it lands after anything else
-- that rewrites K2's recipes.

local function install()
  if not (mods["Krastorio2"] and settings.startup["ethan-k2-eaf-steel"].value) then
    return
  end

  -- K2 routes all steel through coke, and coke comes from wood. That is fine on
  -- Nauvis; anywhere without trees, it's a dead end. Cerys is the worst case:
  -- no wood at all, so steel has to be imported or scraped out of recycling,
  -- which is both limited and tedious. Electric arc furnace steelmaking is a
  -- real process that skips coke and takes carbon directly, so it gives the
  -- wood-free route K2 is missing without undercutting the coke chain: more
  -- energy, worse ratio, available everywhere.
  data:extend({
    {
      type = "recipe",
      name = "ethan-eaf-steel",
      categories = { "electromagnetics", "smelting" },
      energy_required = 16,
      ingredients = {
        { type = "item", name = "carbon", amount = 1 },
        { type = "item", name = "iron-plate", amount = 10 },
      },
      results = {
        { type = "item", name = "steel-plate", amount = 5 },
      },
      enabled = true,
      allow_productivity = true,
    },
  })
end

return { install = install }
