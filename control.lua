-- Control-stage entry point.
--
-- Factorio allows exactly one handler per event, so this file owns every
-- registration and fans each event out to the systems that care: maglev grid
-- power in scripts/maglev.lua, the intra-platform launch button in
-- scripts/intra-platform.lua, and the Cerys cryogenic plant fixup in
-- scripts/cerys-cryo.lua.

local maglev = require("scripts.maglev")
local intra_platform = require("scripts.intra-platform")
local cerys_cryo = require("scripts.cerys-cryo")

local function setup()
  maglev.init()
end

script.on_init(setup)
script.on_configuration_changed(setup)

-- ---------------------------------------------------------------------------
-- Entity lifecycle
-- ---------------------------------------------------------------------------

-- Naming a prototype that no loaded mod defines is a load error, so without
-- se-space-trains there is nothing to register for.
if maglev.present then
  local locomotive_filter = { { filter = "name", name = maglev.locomotive_name } }

  local function on_built(event)
    local entity = event.entity
    if entity and entity.valid then
      maglev.on_built(entity)
    end
  end

  script.on_event(defines.events.on_built_entity, on_built, locomotive_filter)
  script.on_event(defines.events.on_robot_built_entity, on_built, locomotive_filter)
  script.on_event(defines.events.on_space_platform_built_entity, on_built, locomotive_filter)
  script.on_event(defines.events.script_raised_built, on_built, locomotive_filter)
  script.on_event(defines.events.script_raised_revive, on_built, locomotive_filter)

  local function on_removed(event)
    local entity = event.entity
    if entity and entity.valid and entity.name == maglev.locomotive_name then
      maglev.on_removed(entity)
    end
  end

  script.on_event(defines.events.on_entity_died, on_removed)
  script.on_event(defines.events.on_pre_player_mined_item, on_removed)
  script.on_event(defines.events.on_robot_pre_mined, on_removed)
end

-- Maglev is periodic rather than event-driven: crossing from electrified to
-- plain rail doesn't change the train's state. Rewiring is cheap to do rarely;
-- fuel has to be handed over at the rate the collectors produce it, or the
-- locomotive spends most of each interval coasting on an empty buffer.
if maglev.present then
  script.on_nth_tick(maglev.sweep_interval, maglev.sweep)
  script.on_nth_tick(maglev.deliver_interval, maglev.deliver)
end

-- Cerys keeps clearing minable_flag on its cryogenic plants; put it back.
if cerys_cryo.present then
  script.on_nth_tick(cerys_cryo.sweep_interval, cerys_cryo.sweep)
end

-- ---------------------------------------------------------------------------
-- GUI
-- ---------------------------------------------------------------------------

script.on_event(defines.events.on_gui_click, function(event)
  local player = game.get_player(event.player_index)
  local element = event.element
  if player and element and element.valid then
    intra_platform.on_click(player, element)
  end
end)

script.on_event(defines.events.on_gui_closed, function(event)
  local player = game.get_player(event.player_index)
  local element = event.element
  if player and element and element.valid then
    intra_platform.on_closed(player, element)
  end
end)

-- The launch button is per-user and runtime, so it can be turned on or off with
-- the player already standing in remote view. Re-running the same check that
-- puts it on screen adds or removes it on the spot.
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting ~= "ltl-intra-platform-launch" then
    return
  end

  local player = game.get_player(event.player_index)
  if player then
    intra_platform.on_controller_changed(player)
  end
end)

-- Entering and leaving remote view is a controller change, which is what puts
-- the intra-platform launch button on screen and takes it off again.
script.on_event(defines.events.on_player_controller_changed, function(event)
  local player = game.get_player(event.player_index)
  if player then
    intra_platform.on_controller_changed(player)
  end
end)

-- Departing and arriving is what moves a platform in and out of an orbit, and
-- the launch button is only offered to a platform parked in one. Every player
-- aboard is re-checked; the event names the platform, not a player.
script.on_event(defines.events.on_space_platform_changed_state, function(event)
  local space_platform = event.platform
  if not (space_platform and space_platform.valid) then
    return
  end

  for _, player in pairs(game.connected_players) do
    if player.physical_surface == space_platform.surface then
      intra_platform.on_controller_changed(player)
    end
  end
end)

-- The button's position is in logical pixels and its location is physical, so
-- all three of these move it. Density scale is its own axis, independent of the
-- UI scale setting display_scale reports, so it gets its own registration.
for _, event_id in pairs({
  defines.events.on_player_display_resolution_changed,
  defines.events.on_player_display_scale_changed,
  defines.events.on_player_display_density_scale_changed,
}) do
  script.on_event(event_id, function(event)
    local player = game.get_player(event.player_index)
    if player then
      intra_platform.on_display_changed(player)
    end
  end)
end
