// SPDX-License-Identifier: MPL-2.0
package workspace

import "core:fmt"
import "core:os"

Kind :: enum {
	Unknown,
	Mission,
	HEMTT,
	Addon,
}

detect :: proc(root: string) -> Kind {
	if os.is_file(fmt.tprintf("%s/mission.sqm", root)) {return .Mission}
	if os.is_file(fmt.tprintf("%s/.hemtt/project.toml", root)) {return .HEMTT}
	if os.is_file(fmt.tprintf("%s/config.cpp", root)) {return .Addon}
	return .Unknown
}
