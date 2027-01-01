// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/toolchain"
import "core:fmt"

run_wiki :: proc(args: []string) -> int {
	if len(args) == 1 && args[0] == "--help" {
		fmt.println("Usage: a3wb wiki [--check | --help]")
		fmt.println("Start the local arma-wiki-mcp server on standard input and output.")
		fmt.println("--check asks the server to verify its archive and index.")
		fmt.println("ARMA_WIKI_ZIM selects the archive. ARMA_WIKI_INDEX selects the index cache.")
		return 0
	}
	if len(args) > 1 || (len(args) == 1 && args[0] != "--check") {
		fmt.eprintln("Usage: a3wb wiki [--check | --help]")
		return 2
	}
	status, message := toolchain.run_wiki(len(args) == 1)
	if message != "" {fmt.eprintln("a3wb:", message)}
	return status
}
