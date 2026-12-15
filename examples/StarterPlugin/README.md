# Starter Plugin

A small, complete Daylight UI plugin to copy from. In one file it:

- registers as a plugin, with its own settings page (listed under Plugins in `/dui`) and profile
  settings
- draws its own experience bar in place of Daylight UI's (`me.StandIn("xpbar")`)
- adds a Slim frame style, painted with `me.Paint`
- adds a Soft theme card to the Themes row on Look › Appearance
- shows its own setup guide once per character (`/dui starter` opens it again)

To start your own: copy this folder into `Interface\AddOns`, rename the folder, the `.toc` and
`NAME` in `StarterPlugin.lua`, and change what you like. Every call is described in `API.md`,
which ships with Daylight UI.
