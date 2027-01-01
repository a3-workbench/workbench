# Odin source checks

Run both commands from the repository root with Python 3.11 or newer.

```sh
python3 -m quality.check
python3 -m unittest discover -s quality
```

Keep each Odin file within 400 code lines and each named procedure within
80, including its signature and closing brace. Split large files by
responsibility. Extract a procedure when a step can be named and tested
independently.

The check skips blank lines, comments, symlinks and directories named
`.git`, `build`, `dist`, `third_party` or `vendor`. It recognizes
`name :: proc` declarations and counts nested blocks in the enclosing
procedure. The Odin compiler remains responsible for syntax checks.
