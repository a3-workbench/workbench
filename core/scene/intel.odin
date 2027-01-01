// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "../rap"

read_intel :: proc(source: string) -> (mission.Intel, bool) {
	if is_binary(source) {return rap.read_intel(source)}
	return mission.read_intel(source)
}

with_intel :: proc(source: string, settings: mission.Intel) -> (string, bool) {
	if is_binary(source) {return rap.with_intel(source, settings)}
	return mission.with_intel(source, settings)
}
