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

Open it from a player script with `createDialog "A3WB_Dialog";`. The
generated display ID is 7100. The inspector shows each control ID. Buttons
need your own event handlers. Avoid duplicate display IDs or class names
if combining dialogs.

The smoke check uses a fresh path. It creates, moves and resizes a button,
saves and reloads the layout, writes the HPP and renders one frame.

```sh
SDL_VIDEO_DRIVER=dummy SDL_RENDER_DRIVER=software ./a3-workbench --dialog-smoke example.a3dialog
```

This checks the editor locally. The generated dialog still needs in-game verification.
