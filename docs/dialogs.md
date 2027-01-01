# Dialog editor

Open an existing layout or start a new one with the desktop executable.
The parent directory must already exist.

```sh
./a3-workbench --dialog panel.a3dialog
```

Add a label, button or edit box from the toolbar. Drag the control to place
it, or drag its lower right corner to resize it. The 80 by 45 grid maps to
the player's safe zone. Fonts and colors are approximate. The game uses its
own control styles. The Controls list shows the caption and ID of each
widget. Scroll the list and select a row to reach a control behind another
one. Click the Caption field to edit it.

## Display settings

Click a field below the canvas. Type to replace the selected value. Enter
or a click outside applies a valid edit. Escape cancels it. Ctrl+Z and
Ctrl+Y also work for these settings after the edit is applied.

| Field | Purpose | Accepted values |
| --- | --- | --- |
| Class | Name passed to `createDialog` | Up to 48 ASCII letters, digits or underscores. Start with a letter or underscore. |
| IDD | Display ID used by `findDisplay` | Positive decimal integer of up to nine digits |
| IDC | Selected control's ID | 1000 to 99999, unique within this dialog |

Switch between 16:9, 16:10, 4:3 and 21:9 to check placement. These previews
scale the same 80 by 45 grid. Editing and resizing work in each view.
Changing the preview leaves the exported safe-zone expressions unchanged.

## Shortcuts

| Key | Action |
| --- | --- |
| Tab | Cycle through controls, including overlapping ones |
| Arrow keys | Move one cell |
| F2 | Edit the selected caption. Enter accepts, Escape cancels |
| Delete | Remove the selected control |
| Ctrl+Z, Ctrl+Y | Undo or redo up to 32 edits |
| Ctrl+S | Save the editable layout |
| Ctrl+E | Export the current layout as `panel.hpp` |

Save the layout separately from the export. A changed layout on disk blocks
saving. Export requires a new filename, so move the previous HPP aside before
exporting again. The editor supports 48 controls and 48 printable ASCII
characters per caption. Double quotes and backslashes are excluded.

## Try the dialog in a mission

Copy the HPP into the mission directory. Include it once at the top level
of `description.ext`.

```cpp
#include "panel.hpp"
```

The defaults are `createDialog "A3WB_Dialog";` and `findDisplay 7100`. Replace
these with your chosen class and IDD in your scripts. Buttons need your
own event handlers.

Before export the editor checks valid sibling `.a3dialog` files for a
matching class name (case-insensitive) or IDD. It excludes the layout with
the same stem as the HPP. Files outside the folder, hand-written HPPs and
mission configs still need manual review. Keep dialog layouts together in
a folder with at most 8192 entries. Original version 1 layouts load with
the defaults. Custom display names or IDs use a version 2 header.

The smoke check uses a fresh path. It creates, moves and resizes a button,
saves and reloads the layout, writes the HPP and renders one frame.

```sh
SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software ./a3-workbench --dialog-smoke example.a3dialog
```

This checks the editor locally. The generated dialog still needs in-game verification.
