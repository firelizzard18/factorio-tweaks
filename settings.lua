-- Every tweak in this mod is gated on one of these. Settings are defined
-- unconditionally, whether or not the mod they affect is installed: skipping the
-- definition would hide them, but Factorio drops stored values for settings that
-- don't exist, so toggling a mod off and back on would silently reset them. Each
-- description names the mod it needs instead, and a setting whose mod isn't
-- loaded simply does nothing.

data:extend({
  -- -------------------------------------------------------------------------
  -- Maglev
  -- -------------------------------------------------------------------------
  {
    type = "bool-setting",
    name = "ethan-maglev",
    setting_type = "startup",
    default_value = true,
    order = "a[maglev]-a[enable]",
  },
  -- Renders the per-locomotive maglev collector and supply pole that are
  -- normally invisible, so the copper wire to the rail network can be seen.
  -- Startup, because it only changes prototype appearance.
  {
    type = "bool-setting",
    name = "ethan-maglev-debug-visible",
    setting_type = "startup",
    default_value = false,
    order = "a[maglev]-y[debug-visible]",
  },
  -- Parks each pair on the track where its locomotive was built instead of out
  -- in the hinterlands. Deliberately separate from the setting above, so the
  -- far-parked pairs can be looked at where they actually are.
  {
    type = "bool-setting",
    name = "ethan-maglev-debug-park-in-place",
    setting_type = "startup",
    default_value = false,
    order = "a[maglev]-z[debug-park-in-place]",
  },

  -- -------------------------------------------------------------------------
  -- Interface
  -- -------------------------------------------------------------------------
  -- Per-user and runtime: it adds nothing to the world, it only puts a button on
  -- one player's screen, so it can be turned off mid-game and by one player
  -- without affecting anyone else.
  {
    type = "bool-setting",
    name = "ethan-intra-platform-launch",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "f[interface]-a[intra-platform-launch]",
  },

  -- -------------------------------------------------------------------------
  -- Cerys
  -- -------------------------------------------------------------------------
  -- Dissociation, lubricant synthesis and the superconductor recipe move
  -- together: taking light oil out of dissociation is what forces the other two.
  {
    type = "bool-setting",
    name = "ethan-cerys-methane-chemistry",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-a[methane-chemistry]",
  },
  {
    type = "bool-setting",
    name = "ethan-cerys-plastic-from-methane",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-b[plastic-from-methane]",
  },
  {
    type = "bool-setting",
    name = "ethan-cerys-movable-cryo-plants",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-d[movable-cryo-plants]",
  },
  {
    type = "bool-setting",
    name = "ethan-cerys-ruins-are-local",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-c[ruins-are-local]",
  },
  {
    type = "bool-setting",
    name = "ethan-cerys-logistic-drops",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-e[logistic-drops]",
  },
  {
    type = "bool-setting",
    name = "ethan-cerys-hydrogen-bomb-fuel",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-f[hydrogen-bomb-fuel]",
  },
  {
    type = "bool-setting",
    name = "ethan-cerys-rhu-heaters",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-g[rhu-heaters]",
  },
  {
    type = "bool-setting",
    name = "ethan-cerys-breeder-cells",
    setting_type = "startup",
    default_value = true,
    order = "b[cerys]-h[breeder-cells]",
  },

  -- -------------------------------------------------------------------------
  -- Other mods
  -- -------------------------------------------------------------------------
  {
    type = "bool-setting",
    name = "ethan-k2-eaf-steel",
    setting_type = "startup",
    default_value = true,
    order = "c[krastorio]-a[eaf-steel]",
  },
  {
    type = "bool-setting",
    name = "ethan-moshine-tech-reorder",
    setting_type = "startup",
    default_value = true,
    order = "d[moshine]-a[tech-reorder]",
  },
  {
    type = "bool-setting",
    name = "ethan-molten-reduction",
    setting_type = "startup",
    default_value = true,
    order = "e[molten-reduction]-a[enable]",
  },
})
