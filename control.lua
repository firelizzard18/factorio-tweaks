-- Control-stage entry point.
--
-- Factorio allows exactly one handler per event, so this file owns every
-- registration and fans each event out to the systems that care: maglev grid
-- power in scripts/maglev.lua, the intra-platform launch button in
-- scripts/intra-platform.lua, and the Cerys ruin fixup in
-- scripts/cerys-minable.lua.

local maglev = require("scripts.maglev")
local intra_platform = require("scripts.intra-platform")
local cerys_minable = require("scripts.cerys-minable")

-- Loading a save raises no controller change, so a player who was already in
-- remote view gets no button unless the panel happened to be in the save's GUI.
-- Re-running the check for everyone on init and on mod changes covers that.
local function setup()
  maglev.init()

  if intra_platform.present then
    for _, player in pairs(game.players) do
      intra_platform.on_controller_changed(player)
    end
  end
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

-- Cerys keeps clearing minable_flag on its cryogenic plants and crushers; put it
-- back.
if cerys_minable.present then
  script.on_nth_tick(cerys_minable.sweep_interval, cerys_minable.sweep)
end

-- ---------------------------------------------------------------------------
-- GUI
-- ---------------------------------------------------------------------------

-- Every GUI event here belongs to the launch button, so without Space Age none
-- of them are worth registering at all.
if intra_platform.present then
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
    if event.setting ~= "ethan-intra-platform-launch" then
      return
    end

    local player = game.get_player(event.player_index)
    if player then
      intra_platform.on_controller_changed(player)
    end
  end)

  -- A player joining a running multiplayer game is the other way to arrive in
  -- remote view without a controller change, so it gets the same check.
  script.on_event(defines.events.on_player_joined_game, function(event)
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
end
