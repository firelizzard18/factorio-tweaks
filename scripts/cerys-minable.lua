-- Cerys clears minable_flag on every Fulgoran cryogenic plant and crusher, both
-- when one finishes repairing and on init, so a repaired machine can never be
-- picked up and moved. That is deliberate on Cerys' part, not a bug, which is
-- why this is opt-out: the prototypes are minable and the items exist, so
-- putting the flag back is enough to override the decision for anyone who wants
-- to.
--
-- Periodic rather than event-driven: the flag is cleared by another mod's code
-- on entities we get no event for, so there is nothing to hook.
--
-- destructible is deliberately left alone. Cerys machines cannot be crafted,
-- only repaired, so letting them be destroyed is unrecoverable.

local cerys_minable = {}

local names = { "cerys-fulgoran-cryogenic-plant", "cerys-fulgoran-crusher" }

-- Naming a prototype no loaded mod defines is an error, so control.lua skips the
-- registration entirely without Cerys.
cerys_minable.present = script.active_mods["Cerys-Moon-of-Fulgora"] ~= nil
  and settings.startup["ethan-cerys-movable-cryo-plants"].value

cerys_minable.sweep_interval = 300

function cerys_minable.sweep()
  local surface = game.surfaces["cerys"]
  if not surface then
    return
  end

  for _, entity in pairs(surface.find_entities_filtered({ name = names })) do
    entity.minable_flag = true
  end
end

return cerys_minable
