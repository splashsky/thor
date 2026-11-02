package main

import "core:os"

import "seam:machine"
import "seam:object"
import "seam:target"
import "seam:ir"
import "seam:codegen"

write_object :: proc(path: string, input: machine.Artifact, description: target.Description) -> bool {
	output, error := object.create_coff(context.allocator, description, input)
	if error != .None {return false}
	defer object.destroy_artifact(&output)
	info, info_error := object.artifact_info(output)
	if info_error != .None {return false}
	bytes := make([]u8, int(info.bytes), context.allocator)
	if bytes == nil {return false}
	defer delete(bytes, context.allocator)
	if object.copy_bytes(output, bytes) != .None {return false}
	return os.write_entire_file(path, bytes) == nil
}

main :: proc() {os.exit(run())}

run :: proc() -> int {
	if len(os.args) != 3 && len(os.args) != 4 {return 2}
	description := target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
	caller: machine.Artifact
	if len(os.args) == 4 && os.args[3] == "ir" {
		module, module_error := ir.create_i32_call(context.allocator, "call_value", "helper_function", .Export, .C, {1, 0, 0})
		if module_error != .None {return 1}
		made, _, code_error := codegen.emit_i32_call(context.allocator, description, module)
		ir.destroy_module(&module)
		if code_error != .None {return 1}
		caller = made
	} else if len(os.args) == 3 {
		// Win64 shadow space and stack alignment surround a relative call.
		code := [14]u8{0x48, 0x83, 0xec, 0x28, 0xe8, 0, 0, 0, 0, 0x48, 0x83, 0xc4, 0x28, 0xc3}
		names := [1]string{"helper_function"}
		fixups := [1]machine.Fixup{{1, 5, 2, 1, .PC_Relative_32}}
		made, caller_error := machine.create_text_with_externals(context.allocator, code[:], "call_value", .Export, names[:], fixups[:])
		if caller_error != .None {return 1}
		caller = made
	} else {return 2}
	defer machine.destroy_artifact(&caller)
	// The relocation addend skips the initial NOP in the callee.
	helper_code := [7]u8{0x90, 0xb8, 42, 0, 0, 0, 0xc3}
	helper, helper_error := machine.create_text(context.allocator, helper_code[:], "helper_function", .Export)
	if helper_error != .None {return 1}
	defer machine.destroy_artifact(&helper)
	if !write_object(os.args[1], caller, description) || !write_object(os.args[2], helper, description) {return 1}
	return 0
}
