local carbon_rate = {
  ["molten-iron"] = 3 / 100,
  ["molten-copper"] = 2 / 100,
}

local function gcd(a, b)
  while b ~= 0 do
    a, b = b, a % b
  end
  return a
end

local function is_clean(n)
  return n <= 20 or n % 50 == 0 or n % 25 == 0 or n % 20 == 0 or n % 10 == 0 or n % 5 == 0
end

local function find_clean_count(molten_amount, product_amount)
  local g = gcd(molten_amount, product_amount)
  local m, p = molten_amount / g, product_amount / g
  local best
  for mult = 1, 1000 do
    local product_count = p * mult
    local molten_raw = m * mult
    if molten_raw >= 100 then
      if is_clean(product_count) then
        return product_count, molten_raw
      end
      best = best or { product_count, molten_raw }
    end
  end
  return best[1], best[2]
end

local function harvest_casting_recipes()
  local found = {}
  for name, rec in pairs(data.raw.recipe) do
    local ingredients = rec.ingredients or {}
    if #ingredients == 1 and ingredients[1].name and ingredients[1].name:find("^molten%-") then
      local molten_name = ingredients[1].name
      local product = rec.results and rec.results[1]
      local item = product and data.raw.item[product.name]
      local subgroup = item and item.subgroup
      if
        item
        -- Only raw materials and intermediate products (no melting down pipes).
        and (subgroup == "raw-material" or subgroup == "intermediate-product")
        -- Exclude steel because productivity would lead to infinite resources.
        and not product.name:find("steel")
      then
        table.insert(found, {
          molten_name = molten_name,
          molten_amount = ingredients[1].amount,
          product_name = product.name,
          product_amount = product.amount,
        })
      end
    end
  end
  return found
end

local function install()
  if not settings.startup["ethan-molten-reduction"].value then
    return
  end

  for _, entry in pairs(harvest_casting_recipes()) do
    local rate = carbon_rate[entry.molten_name]
    if rate then
      local product_count, molten_raw = find_clean_count(entry.molten_amount, entry.product_amount)
      local carbon_amount = math.ceil(molten_raw * rate)
      local molten_output = math.floor(molten_raw * 0.95)

      local product_item = data.raw.item[entry.product_name]

      data:extend({
        {
          type = "recipe",
          name = "ethan-reduce-" .. entry.product_name,
          localised_name = {
            "",
            { "item-name." .. entry.product_name },
            " ",
            { "ethan-molten-reduction.suffix" },
          },
          icon = product_item.icon,
          icons = product_item.icons,
          icon_size = product_item.icon_size,
          icon_mipmaps = product_item.icon_mipmaps,
          categories = { "metallurgy" },
          -- Carbon always second so the ingredient list reads consistently.
          ingredients = {
            { type = "item", name = entry.product_name, amount = product_count },
            { type = "item", name = "carbon", amount = carbon_amount },
          },
          results = {
            { type = "fluid", name = entry.molten_name, amount = molten_output },
          },
        },
      })
    end
  end
end

return { install = install }
