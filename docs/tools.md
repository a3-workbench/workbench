# Asset tools

## Audio

Open a mono or stereo 16-bit PCM WAV in Workbench. Drag across the waveform
to select a range. Ctrl+A restores the full clip. N toggles normalization,
M mixes to mono and Up or Down adjusts gain in dB. Ctrl+S writes a numbered
WAV beside the original. Export strips metadata. Input is limited to 256 MiB.

```sh
a3wb audio radio.wav cue.ogg --start-ms 200 --end-ms 700 --mono --normalize --gain-db -3
```

The CLI also writes WAV. Ogg output requires FFmpeg with libvorbis on PATH
or an absolute path in `A3WB_FFMPEG`.

## Models

Open an OBJ file, drag to orbit and scroll to zoom. F frames the mesh and W
toggles edges. The viewer displays geometry only. Triangulate concave faces
before import. Limits are 32 MiB and 500,000 vertices or triangles.
See [model conversion](models.md) for FBX and P3D export.

## Workshop

Stage only the files you intend to distribute in a separate directory. Use
a PNG or JPEG preview smaller than 1 MiB. Save the manifest outside the
content directory.

```sh
a3wb publish ./staged ./workshop.vdf --title "Training range" --preview ./cover.png
```

This creates a private SteamCMD Workshop manifest for Arma 3 on the local
machine. It contains absolute paths. The command never logs in or uploads.
Omit `--id` for a new item. For an update, supply the existing item ID and
review visibility before submission. Check the content and redistribution
rights before publishing.
