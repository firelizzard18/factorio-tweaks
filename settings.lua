data:extend({
  -- Renders the per-locomotive maglev collector and supply pole that are
  -- normally invisible, so the copper wire to the rail network can be seen.
  -- Startup, because it only changes prototype appearance.
  {
    type = "bool-setting",
    name = "ltl-maglev-debug-visible",
    setting_type = "startup",
    default_value = false,
    order = "z[debug]-a[maglev-visible]",
  },
  -- Parks each pair on the track where its locomotive was built instead of out
  -- in the hinterlands. Deliberately separate from the setting above, so the
  -- far-parked pairs can be looked at where they actually are.
  {
    type = "bool-setting",
    name = "ltl-maglev-debug-park-in-place",
    setting_type = "startup",
    default_value = false,
    order = "z[debug]-b[maglev-park-in-place]",
  },
})
