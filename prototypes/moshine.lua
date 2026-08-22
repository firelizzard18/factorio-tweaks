-- Moshine gates its discovery tech behind the electromagnetic plant, i.e. behind
-- Fulgora. The route this mod actually wants -- neodymium ore for the minimalist
-- rails -- never touches Fulgora, so push that prerequisite down to the magnet
-- tech instead of dropping it. That is where the dependency genuinely lives: the
-- magnet recipe is category "electromagnetics", so an electromagnetic plant is
-- the only thing that can craft it, and everything downstream of magnets stays
-- gated exactly as it was. Discovery is left on coal-liquefaction alone, which
-- lands it right after Vulcanus.
--
-- Final fixes so this runs after Moshine has finished assembling the techs.

local function install()
  if not settings.startup["ethan-moshine-tech-reorder"].value then
    return
  end

  local discovery = data.raw.technology["planet-discovery-moshine"]
  local magnet = data.raw.technology["moshine-tech-magnet"]
  if not (discovery and magnet) then
    return
  end

  for i, prereq in pairs(discovery.prerequisites) do
    if prereq == "electromagnetic-plant" then
      table.remove(discovery.prerequisites, i)
      table.insert(magnet.prerequisites, "electromagnetic-plant")
      break
    end
  end
end

return { install = install }
