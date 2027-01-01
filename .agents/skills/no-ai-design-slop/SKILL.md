---
name: no-ai-design-slop
description: Design and inspect custom Odin and SDL3 controls, panels, dialogs, viewport overlays, icons and screenshots.
---

Start from a rendered Workbench view and identify the task, selection and primary action. Read [editor conventions](../../references/editor.md). Sketch the smallest change in the existing hierarchy. Keep the viewport available when the task requires spatial context.

Use native drawing helpers, atlas glyphs and existing theme tokens. Reserve accent for focus or selection. Use a separator only when it clarifies ownership. Avoid gradients, decorative grids, oversized headings, stock cards, repeated badges and emoji. A graph grid should help align nodes and follow the camera.

Match drawn bounds to input regions. Check pointer capture, keyboard focus, Escape, disabled controls and empty states. Test minimum window size, 1440 by 900, scaled display and a second theme. Inspect text clipping and overlap at native size. Use real screenshots from a synthetic mission. Strip local paths and avoid personal content.
