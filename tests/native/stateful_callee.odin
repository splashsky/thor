package main

import "core:os"

import "seam:machine"
import "seam:object"
import "seam:target"

main :: proc() {os.exit(run())}

run :: proc() -> int {
	if len(os.args) != 2 {return 2}
	// On Windows AMD64 the TEB's LastErrorValue is at GS:[0x68].
	code := [20]u8{0x65, 0x8b, 0x04, 0x25, 0x68, 0, 0, 0, 0x83, 0xc0, 1, 0x65, 0x89, 0x04, 0x25, 0x68, 0, 0, 0, 0xc3}
	text, text_error := machine.create_text(context.allocator, code[:], "g", .Export)
	if text_error != .None {return 1}
	defer machine.destroy_artifact(&text)
	description := target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
	obj, object_error := object.create_coff(context.allocator, description, text)
	if object_error != .None {return 1}
	defer object.destroy_artifact(&obj)
	info, info_error := object.artifact_info(obj)
	if info_error != .None {return 1}
	bytes := make([]u8, int(info.bytes), context.allocator)
	if bytes == nil {return 1}
	defer delete(bytes, context.allocator)
	if object.copy_bytes(obj, bytes) != .None {return 1}
	if os.write_entire_file(os.args[1], bytes) != nil {return 1}
	return 0
}
