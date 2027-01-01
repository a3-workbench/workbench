// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/dialog"
import "core:testing"

@(test)
dialog_aspect_hits :: proc(t: ^testing.T) {
	for _, i in Dialog_Aspect {
		e := Dialog_Editor {
			index = -1,
		}
		dialog_pointer_down(&e, 580 + i * 62, 550)
		testing.expect_value(t, e.aspect, i)
		dialog_action(&e, 1)
		before := e.doc
		b := dialog_widget_bounds(&e, &e.doc.items[0])
		canvas := dialog_bounds(&e)
		dialog_pointer_down(&e, b.x + 2, b.y + 2)
		testing.expect(t, e.dragging && !e.resizing)
		dialog_drag(&e, b.x + 2 + canvas.w / 2, b.y + 2 + canvas.h)
		dialog_commit(&e)
		testing.expect_value(t, e.doc.items[0].x, 44)
		testing.expect_value(t, e.doc.items[0].y, 41)
		dialog_action(&e, 3)
		testing.expect(t, e.doc == before)
		dialog_pointer_down(&e, b.x + b.w - 1, b.y + b.h - 1)
		testing.expect(t, e.dragging && e.resizing)
		dialog_commit(&e)
		dialog.destroy(&e.history)
	}
}
