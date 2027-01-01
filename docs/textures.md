# Convert and edit textures

## Desktop

Choose **Open**, drop a PNG or PAA file onto the window, or run
`a3-workbench sign_co.paa`. Scroll to zoom and double-click the image
to fit it. The checkerboard shows transparency.

Use the mip buttons or Page Up and Page Down to inspect stored PAA
levels. Switching levels keeps flip and alpha changes and restores the
selected level’s native dimensions. Export uses the selected level.
**RGBA** shows transparency, **RGB** ignores it, and **R**, **G**, **B**
and **A** show individual channels in grayscale. Channel isolation affects
only the preview.

Use **Resize** in the inspector to sample the source at 25%, 50%, 100%
or 200%. Each preset works from the original dimensions, rounded to
the nearest whole pixel. The toolbar shows the resulting size. Changing
the zoom does not affect the exported image. For exact dimensions, click a
size field, type the width, press Tab and enter the height. Press Enter
or click **Apply**. Escape cancels the pending size.

Use **Undo** (Ctrl+Z) and **Redo** (Ctrl+Y or Ctrl+Shift+Z) to move through
up to 32 edits, including mip changes and resets.

**Flip X** mirrors the image horizontally. **Flip Y** mirrors it vertically.
The alpha buttons replace the original alpha values with a uniform value,
starting at 255 and changing by 17 per click. **Source** restores the
original alpha while keeping other changes. **Reset** restores the pixels
and zoom from when the file opened.

Choose **PNG** or **PAA** under **Export a copy** to save a numbered file
such as `sign_co-edit-1.png`. Export before opening another file or closing
the window. Edits are held in memory until then. PAA export requires HEMTT.

## Command line

Use `a3wb texture` to make a new PNG or PAA. The destination must not exist.

```sh
a3wb texture sign_co.paa sign.png
a3wb texture sign.png mirrored.png --flip-x
a3wb texture mirrored.png edited_co.paa --resize 512 256
a3wb texture edited_co.paa faded_ca.paa --alpha 128
```

- `--flip-x` mirrors left to right. `--flip-y` mirrors top to bottom.
- `--resize WIDTH HEIGHT` samples the nearest pixel at each new pixel center.
- `--alpha 0..255` replaces every pixel's alpha. Zero is transparent and 255
  is opaque. Omit it to preserve per-pixel alpha.

Input can be an 8-bit PNG or a [supported PAA](paa.md). The command reads
only the first mipmap. Files must fit within 128 MiB. Images may have up to
8192 pixels per side and 16,777,216 pixels total.

PNG output uses 8-bit RGBA. PAA output requires powers of two of at least
four pixels per side. The command stages an edited PNG, runs HEMTT's
`utils paa convert` and verifies the generated texture dimensions before
writing the destination. Keep the original PNG for further edits. Repeated
DXT compression loses detail, and converting a PAA regenerates its mipmaps
and discards custom tags.

## Test the converter

`a3-workbench --texture-smoke` exercises the desktop toolbar and PNG export
using a temporary texture. It checks that two exports leave the original
intact and that a failed load keeps the current image visible.

Run `odin test core/texture` in the build image. For an end-to-end Linux
check, place HEMTT next to the CLI or on PATH and run
`bash scripts/test-textures.sh dist/linux/a3wb`. The script creates synthetic
textures in a temporary directory and checks flips, DXT conversion, output
dimensions, invalid arguments and overwrite protection.
