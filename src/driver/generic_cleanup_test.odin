package driver

import "core:mem"
import "core:testing"

@(test)
generic_length_storage_is_released :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	context.allocator = mem.tracking_allocator(&tracker)
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc($N: int, v: [N]int) { _ = v }\nmain :: proc() { a: [0]int; f(0, a) }\n")
	if !testing.expect(t, ok) {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}
