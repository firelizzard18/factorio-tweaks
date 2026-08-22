-- Cerys whitelists construction robots for orbital cargo drops but not logistic
-- robots, which makes the drop site useless for anything but building. Same
-- call, same stage as Cerys' own (data-updates.lua), so PlanetsLib has the
-- whitelist assembled before it is read.
if PlanetsLib and data.raw.planet["cerys"] and settings.startup["ethan-cerys-logistic-drops"].value then
  PlanetsLib.add_entity_type_to_planet_cargo_drops_whitelist("cerys", "logistic-robot")
end
