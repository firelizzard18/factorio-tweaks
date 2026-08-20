-- Cerys clears minable_flag on every Fulgoran cryogenic plant, both when one
-- finishes repairing and on init, so a repaired plant can never be picked up and
-- moved. The prototype itself is minable and the item exists; only the runtime
-- flag stands in the way, so this puts it back.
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
