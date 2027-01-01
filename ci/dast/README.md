# CLI smoke test

Run `make linux` followed by `make dast`. The test creates a temporary
loopback HTTP fixture and runs one local Nuclei template. The fixture accepts
three fixed paths. Each runs a predefined CLI command. The check requires the
expected exit code and output for a mission folder, an empty folder and help.
Missing results fail the run.

The HTTP fixture exists only during this test. The check covers the CLI
contract. It does not assess a production web service, game sessions, the
desktop interface or the security of future network features.
