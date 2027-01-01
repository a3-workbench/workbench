# Editor conventions

The title bar owns menus and command search. The toolbar owns document actions, selection, snapping, view modes and launch controls. The outliner lists entity groups. The inspector shows selected fields and a minimap. Keep the status bar available for errors and resource use.

Read `apps/desktop/workbench.odin` for regions and button registration, `preferences.odin` for themes, `ui_assets.odin` for the icon atlas and `events.odin` for dispatch. The last registered hit region wins. Convert SDL coordinates once and consume modal events before viewport actions.

Use the [split view](../../docs/screenshots/survey.webp) and [graphics settings](../../docs/screenshots/graphics.webp) to compare spacing and hierarchy. See [branding](../../branding/README.md) for the wordmark.
