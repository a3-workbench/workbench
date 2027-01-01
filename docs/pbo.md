# List an addon or mission archive

```sh
a3wb list "addons/example.pbo"
```

The command prints one relative file name per line in archive order. Paths
retain their original separators and spelling. No files are extracted.
Exit status 0 means the index was read, 1 means the input was inaccessible,
unsupported or malformed, and 2 means incorrect command usage. A failed
read writes a diagnostic to standard error without printing a partial list.

The reader accepts a [PBO header](https://community.bistudio.com/wiki/PBO_File_Format)
with optional properties, ordinary or compressed records, a zero terminator
and an optional 21-byte trailer. It computes data offsets from stored sizes.
It checks payload bounds and trailer structure without decompressing data,
validating the digest or verifying signatures.

Limits are 16 MiB of header data, 100,000 entries and 4096 bytes per string.
File names must use printable ASCII. Absolute paths, drive prefixes, empty
segments and dot segments are rejected. The names are for display only.
