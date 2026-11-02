package main

import "core:os"
import "core:fmt"

main :: proc() {
	if len(os.args) != 3 {os.exit(2)}
	path := os.args[1]
	if path == "__child_local_marker__" {
		working, error := os.get_working_directory(context.allocator)
		if error != nil {os.exit(1)}
		path = fmt.tprintf("%s/started", working)
		delete(working, context.allocator)
	}
	if os.write_entire_file(path, "started") != nil {os.exit(1)}
	os.write_string(os.stdout, "native child\n")
	os.exit(0)
}
