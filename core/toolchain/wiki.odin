// SPDX-License-Identifier: MPL-2.0
package toolchain


WIKI :: "arma-wiki-mcp.exe" when ODIN_OS == .Windows else "arma-wiki-mcp"

run_wiki :: proc(check: bool) -> (status: int, message: string) {
	tool := find_tool(WIKI)
	if tool == "" {return 127, "install arma-wiki-mcp beside a3wb or on PATH"}
	if check {
		return run_child({tool, "-check"}, "", "arma-wiki-mcp")
	}
	// Inherit the caller's directory and environment, including relative ZIM/index paths.
	return run_child({tool}, "", "arma-wiki-mcp")
}
