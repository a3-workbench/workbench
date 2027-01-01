# Binary mission inspection


`a3wb inspect mission.sqm` prints the format, class count, entity count and waypoint count. The CLI limits input to 32 MiB.

`rap.inspect(source)` accepts the bytes of an Eden version 54 mission as
an Odin string. It returns a summary and an error. On success (`.None`),
the summary counts all declared classes and all numbered entity records
under the mission's entity lists, including groups and layers. Waypoints
are a subset of those entities. On failure the summary is empty.

The reader follows the [ArmA raP layout](https://community.bohemia.net/wiki/raP_File_Format_-_Elite)
with contiguous Eden class bodies, end offsets and an empty enum table.
Each child must begin at the current cursor. The reader never seeks to a
supplied address. It limits input to 64 MiB, classes to 100,000, entries
and array elements combined to one million, and nesting to 128 levels.

These are structural checks. The reader does not resolve references, check
addon availability, export text or change any file. Other encoders, versions
and nonempty enum tables may produce valid files outside this subset.

For position edits, `rap.with_positions` works on an owned copy and
reparses it. It changes only the numeric fields of the requested axes.
Integer coordinates remain integers when possible. Fractional coordinates
use the format's 32-bit floats. The [mission editor](mission.md) checks
the decoded positions and metadata before creating a separate file.

Run `odin test core/rap` in the build container. The test fixture is synthetic.
