# PAA texture previews

Open a file with `a3-workbench texture.paa` or drop it on the window.
Scroll to zoom. Double-click to fit. The file size limit is 128 MiB.
A failed load keeps the previous preview visible.

## Decoder

`core/paa` reads the first mipmap of DXT1 and DXT5 textures, including
those compressed with raw LZO1X. It returns RGBA8 pixels in row order. It does not apply
color management or material settings.

Call `image, err := paa.decode(data)` with a bounded byte slice. On success
(`err == .None`), use `image.width`, `image.height` and `image.pixels`. The
caller owns the result and must release it with `delete(image.pixels)`.
On error the image is empty.

The decoder checks tag boundaries and requires the unpacked payload size
to match the 4 by 4 block grid. It clips partial blocks at the edges.
The high bit of the width field selects [LZO1X version 0](https://docs.kernel.org/staging/lzo.html).
The temporary buffer holds only the expected DXT blocks. Invalid back-references,
missing end markers and extra compressed bytes return `.LZO`.
Dimensions cannot exceed 8192 on either axis or 16,777,216 pixels in total
(64 MiB of decoded pixels). Palettes, swizzle and procedural tags are
unsupported. Smaller mipmaps and trailing bytes are outside preview validation.

Run `odin test core/paa` in the build container. Tests use hand-authored
blocks for color interpolation, alpha, edge clipping and malformed headers.
Compressed samples cover both DXT variants, overlapping copies and truncated streams.
See the [PAA format notes](https://community.bistudio.com/wiki/PAA_File_Format)
for the container layout.
