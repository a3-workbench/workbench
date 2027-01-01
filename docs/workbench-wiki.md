# Use the offline Arma wiki

Install [arma-wiki-mcp](https://github.com/a3-workbench/arma-mcp) beside `a3wb` or in an absolute
directory on `PATH`. On Windows use `arma-wiki-mcp.exe`. The adjacent server
takes precedence. Empty and relative search entries are ignored.

Supply your own ZIM archive. Workbench does not ship or download the archive.
Set `ARMA_WIKI_ZIM` to its path. Set `ARMA_WIKI_INDEX` to a writable cache file
if you want to override the server's default. Use absolute paths when the
client's working directory can change.

```sh
export ARMA_WIKI_ZIM="$HOME/Arma/community.bistudio.com.text.zim"
export ARMA_WIKI_INDEX="$HOME/Arma/arma-wiki.index.gz"
a3wb wiki --check
```

This runs the server's `-check` command. It opens the archive, loads or
builds the index and prints JSON metadata before exiting. First use can
take longer while the server builds its index. Use `a3wb wiki --help` for
local usage information without starting the server.

## Connect an MCP client

Configure the client to run `a3wb wiki` over standard input and output.
For clients using an `mcpServers` configuration, replace the example paths
with local paths.

```json
{
  "mcpServers": {
    "arma-wiki": {
      "command": "/opt/workbench/a3wb",
      "args": ["wiki"],
      "env": {
        "ARMA_WIKI_ZIM": "/data/arma/wiki.zim",
        "ARMA_WIKI_INDEX": "/data/arma/arma-wiki.index.gz"
      }
    }
  }
}
```

The server inherits the environment and working directory. Protocol
messages go to standard output and diagnostics to standard error. Ask
the client to call `arma_info` to confirm it can read the archive.

Workbench returns 127 if the server is missing, 126 if it cannot run
and 2 for invalid wrapper arguments. Otherwise it forwards the server's
exit status.
