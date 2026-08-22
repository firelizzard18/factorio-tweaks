-- Intra-platform launch: a button offering to send the player from the space
-- platform they are standing on to another one, alongside the vanilla "drop to
-- a planet" control.
--
-- Clicking it lists the force's other platforms parked at the same space
-- location and launches the player to the one they pick, riding a cargo pod.
--
-- It lives in player.gui.screen at a hand-tuned pixel offset, because the map
-- and remote view chrome it sits next to is not an anchorable GUI:
-- defines.relative_gui_type covers entity GUIs and a handful of full-screen
-- menus, and has no entry for either view. gui.top would lay the button out for
-- free but puts it in the mod button strip on the far side of the screen, and
-- it draws under the engine's own chrome.

local platform = {}

local button_name = "ethan-intra-platform-launch"
local panel_name = "ethan-intra-platform-panel"
local picker_name = "ethan-intra-platform-picker"

-- Offsets in logical pixels, scaled by the player's UI scale on the way into
-- element.location, which is physical. Tuned against the vanilla remote view
-- toolbar at 100%.
local offset_x = 235
local offset_y = 48

-- Gate on space age because that's what adds platforms in the first place.
platform.present = script.active_mods["space-age"] ~= nil

local show, hide, place, wanted
local open_picker, close_picker, launch, destinations, location_name, print_error

-- ---------------------------------------------------------------------------
-- Event entry points, called from control.lua
-- ---------------------------------------------------------------------------

-- Entering remote view swaps the player onto the remote controller and leaving
-- it swaps them back, so one handler covers both directions.
---@param player LuaPlayer
function platform.on_controller_changed(player)
  if wanted(player) then
    show(player)
  else
    hide(player)
  end
end

-- The offsets are in logical pixels but element.location is physical, so a
-- change to either resolution or UI scale moves where the button belongs.
-- Nothing to do when it is not on screen: it is placed on the way in.
---@param player LuaPlayer
function platform.on_display_changed(player)
  local panel = player.gui.screen[panel_name]
  if panel then
    place(player, panel)
  end
end

-- Both the button and the picker's rows come through here. Rows carry the
-- destination's platform index in their tags rather than parsing it back out of
-- the element name.
---@param player LuaPlayer
---@param element LuaGuiElement
function platform.on_click(player, element)
  if element.name == button_name then
    if player.gui.top[picker_name] then
      close_picker(player)
    else
      open_picker(player)
    end
    return
  end

  local index = element.tags.ethan_platform
  if type(index) ~= "number" then
    return
  end

  local destination = player.force.platforms[index]
  close_picker(player)
  if destination and destination.valid then
    launch(player, destination)
  end
end

-- ESC / clicking away. player.opened is the picker while it is up, so the
-- engine closes it the same way it closes any other frame.
---@param player LuaPlayer
---@param element LuaGuiElement
function platform.on_closed(player, element)
  if element.name == picker_name then
    element.destroy()
  end
end

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- The order here is the whole trick, and every step of it was necessary in
-- testing:
--
-- The pod has to exist before leave_space_platform, because it is created from
-- the hub the player is still in. leave_space_platform is what gives them a
-- character at all -- on a platform the engine parks them in the hub on the
-- remote controller, and set_passenger silently does nothing to a player in
-- that state, seating neither a character nor a LuaPlayer. exit_remote_view
-- puts the camera on the pod; without it the pod launches and the view stays
-- behind. Assigning the destination is what launches, so it goes last.
--
-- Note the pod flies backwards for a moment at the transition: vanilla only
-- authors platform<->planet processions, so this borrows a platform departure
-- and a platform arrival, which point opposite ways.
---@param player LuaPlayer
---@param destination LuaSpacePlatform
function launch(player, destination)
  local origin = player.physical_surface.platform
  local hub = origin and origin.hub
  local pod = hub and hub.valid and hub.create_cargo_pod({})
  if not pod then
    print_error(player, { "ethan-intra-platform.no-hatch" })
    return
  end

  player.leave_space_platform()
  pod.set_passenger(player.character)
  player.opened = nil
  player.exit_remote_view()
  pod.cargo_pod_destination = {
    type = defines.cargo_destination.station,
    station = destination.hub,
  }
end

---@param player LuaPlayer
function open_picker(player)
  -- Two different nothings: standing somewhere that is not a platform parked in
  -- an orbit means there is no orbit to launch within, and parked there may
  -- simply be nothing else parked alongside. The button is shown throughout
  -- remote view, so both are reachable by clicking it.
  local surface = player.physical_surface
  local origin = surface and surface.platform
  if not (origin and location_name(origin)) then
    print_error(player, { "ethan-intra-platform.not-in-orbit" })
    return
  end

  local list = destinations(player)
  if #list == 0 then
    print_error(player, { "ethan-intra-platform.no-destinations" })
    return
  end

  -- gui.top, unlike the button: laid out for free, it lands immediately right of
  -- the surfaces list, which is where the button is overlaid anyway. Nothing to
  -- position by hand, and nothing to re-position when the display changes.
  local frame = player.gui.top.add({
    type = "frame",
    name = picker_name,
    caption = { "ethan-intra-platform.picker-title" },
    direction = "vertical",
  })

  -- The vanilla surface list's structure, and the same one the network summary's
  -- panes use: a deep frame holding a list_box_scroll_pane of list_box_item
  -- buttons. Plain buttons in a plain frame is what read as a row of controls
  -- rather than a list.
  local content = frame.add({ type = "frame", style = "inside_deep_frame" })
  local pane = content.add({ type = "scroll-pane", style = "list_box_scroll_pane" })

  -- A scroll pane is horizontally squashable by default, so it collapses to a
  -- narrow column and scrolls the names that do not fit. Refusing to be squashed
  -- is what makes it take its content's width instead; the stretchable rows below
  -- then all come out as wide as the longest one. (horizontal_scroll_policy is
  -- the prototype-stage spelling of this and is not on runtime LuaStyle.)
  pane.style.horizontally_squashable = false
  pane.style.maximal_height = 400

  for _, candidate in pairs(list) do
    local row = pane.add({
      type = "button",
      style = "list_box_item",
      caption = candidate.name,
      tags = { ethan_platform = candidate.index },
    })
    row.style.horizontally_stretchable = true
    row.style.horizontal_align = "left"
  end

  player.opened = frame
end

---@param player LuaPlayer
function close_picker(player)
  local frame = player.gui.top[picker_name]
  if frame then
    frame.destroy()
  end
end

-- Platforms in the same orbit, which is the only pair a pod can fly between:
-- the destination has to be somewhere, and a platform in transit reports no
-- space_location at all. force.platforms includes platforms pending deletion,
-- hence the scheduled_for_deletion check.
---@param player LuaPlayer
---@return LuaSpacePlatform[]
function destinations(player)
  local origin = player.physical_surface.platform
  local here = origin and location_name(origin)
  if not here then
    return {}
  end

  local list = {}
  for _, candidate in pairs(player.force.platforms) do
    if
      candidate.valid
      and candidate.index ~= origin.index
      and candidate.scheduled_for_deletion == 0
      and candidate.hub
      and candidate.hub.valid
      and location_name(candidate) == here
    then
      list[#list + 1] = candidate
    end
  end
  return list
end

-- space_location is a SpaceLocationID: either the prototype or its name.
---@param space_platform LuaSpacePlatform
---@return string?
function location_name(space_platform)
  local location = space_platform.space_location
  if type(location) == "string" then
    return location
  end
  return location and location.name
end

-- The button sits in a panel rather than directly on the screen, because the
-- shadow that makes the vanilla toolbar buttons look inset comes from the panel
-- the shortcut bar puts them in, not from frame_action_button. A bare button, or
-- one in a plain flow, draws no shadow at all.
---@param player LuaPlayer
function show(player)
  local screen = player.gui.screen
  local panel = screen[panel_name]
  if not panel then
    panel = screen.add({
      type = "frame",
      name = panel_name,
      style = "shortcut_bar_inner_panel",
    })
    panel.add({
      type = "sprite-button",
      name = button_name,
      style = "frame_action_button",
      sprite = "entity/cargo-pod",
      tooltip = { "ethan-intra-platform.launch-tooltip" },
    })
  end

  place(player, panel)
  panel.bring_to_front()
end

---@param player LuaPlayer
function hide(player)
  local panel = player.gui.screen[panel_name]
  if panel then
    panel.destroy()
  end
  close_picker(player)
end

-- display_scale only. display_density_scale is a separate axis and is measurably
-- not a factor here: with the two set differently, offsets scaled by both land
-- in the wrong place.
---@param player LuaPlayer
---@param panel LuaGuiElement
function place(player, panel)
  local scale = player.display_scale
  panel.location = { x = offset_x * scale, y = offset_y * scale }
end

-- Remote view and the setting, and nothing else. Gating visibility on whether
-- the player was standing on a parked platform was unreliable in ways that were
-- not worth chasing: the state is only re-checked when something raises an
-- event we listen for, and there was always another case where it wasn't,
-- leaving the button missing when it should have been there. A button that is
-- always present and sometimes refuses beats one that is sometimes absent, so
-- the check moved to the click, where a state that cannot launch says so.
---@param player LuaPlayer
function wanted(player)
  if not settings.get_player_settings(player)["ethan-intra-platform-launch"].value then
    return false
  end

  return player.controller_type == defines.controllers.remote
end

---@param player LuaPlayer
---@param message LocalisedString
function print_error(player, message)
  player.print(message, { color = { r = 1, g = 0.3, b = 0.3 }, sound_path = "utility/cannot_build" })
end

return platform
