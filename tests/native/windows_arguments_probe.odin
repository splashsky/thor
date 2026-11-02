package main

import "core:mem"
import "core:os"

import "seam:platform"

write_all :: proc(file: ^os.File, bytes: []u8) -> bool {
	remaining := bytes
	for len(remaining) > 0 {
		count, error := os.write(file, remaining)
		if error != nil || count <= 0 {return false}
		remaining = remaining[count:]
	}
	return true
}

main :: proc() {os.exit(run())}

run :: proc() -> int {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	arguments, error := platform.current_process_arguments(allocator)
	if error != .None || len(arguments) == 0 {return 1}
	ok := true
	for argument in arguments[1:] {
		if u64(len(argument)) > u64(max(u32)) {ok = false; break}
		size := u32(len(argument))
		prefix := [4]u8{u8(size & 0xff), u8((size >> 8) & 0xff), u8((size >> 16) & 0xff), u8(size >> 24)}
		if !write_all(os.stdout, prefix[:]) || !write_all(os.stdout, transmute([]u8)argument) {ok = false; break}
	}
	platform.destroy_process_arguments(&arguments, allocator)
	if !ok || len(tracker.allocation_map) != 0 {return 1}
	return 0
}
