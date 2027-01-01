---
name: mission-formats
description: Change SQM and raP readers or writers, mission sections, group routes, attribute edits or safe exports.
---

Trace an edit through the [source map](../../references/source-map.md). Exercise both text and binary fixtures. Include malformed counts, duplicate IDs, truncated arrays, unsupported tokens and a nested group. Keep unknown fields intact. Distinguish SQM east, elevation, north from SQF east, north, elevation.

Encode into an owned buffer. Reopen the result and compare entity identity, class, group membership and unrelated attributes. Exercise undo, redo, section switching, an existing destination and an externally changed source. Confirm failure leaves the original untouched.

Use [mission controls](../../../docs/mission.md) for an offline pass. Treat exported SQF as data. Report whether Eden validation was actually performed.
