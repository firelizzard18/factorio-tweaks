-- Cerys clears minable_flag on every Fulgoran cryogenic plant, both when one
-- finishes repairing and on init, so a repaired plant can never be picked up and
-- moved. That is deliberate on Cerys' part, not a bug, which is why this is
-- opt-out: the prototype is minable and the item exists, so putting the flag
-- back is enough to override the decision for anyone who wants to.
--
-- Periodic rather than event-driven: the flag is cleared by another mod's code
-- on entities we get no event for, so there is nothing to hook.
--
-- destructible is deliberately left alone. Cerys plants cannot be crafted, only
-- repaired, so letting them be destroyed is unrecoverable.

local cerys_cryo = {}

local plant_name = "cerys-fulgoran-cryogenic-plant"

-- Naming a prototype no loaded mod defines is an error, so control.lua skips the
-- registration entirely without Cerys.
cerys_cryo.present = script.active_mods["Cerys-Moon-of-Fulgora"] ~= nil
  and settings.startup["ethan-cerys-movable-cryo-plants"].value

cerys_cryo.sweep_interval = 300

function cerys_cryo.sweep()
  local surface = game.surfaces["cerys"]
  if not surface then
    return
  end

  for _, plant in pairs(surface.find_entities_filtered({ name = plant_name })) do
    plant.minable_flag = true
  end
end

return cerys_cryo
