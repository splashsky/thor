package main

import "core:os"
import "core:strconv"

import "seam:machine"
import "seam:object"
import "seam:target"
import "seam:ir"
import "seam:codegen"

main :: proc() {
	if len(os.args) != 6 {os.exit(2)}
	parsed_value, value_ok := strconv.parse_int(os.args[1], 10)
	if !value_ok || parsed_value < int(min(i32)) || parsed_value > int(max(i32)) {os.exit(2)}
	value := i32(parsed_value)
	root: machine.Root_Reason
	switch os.args[4] {
	case "entry": root = .Entry
	case "export": root = .Export
	case: os.exit(2)
	}
	description := target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
	text: machine.Artifact
	switch os.args[5] {
	case "fixed":
		// Fixed bytes independently exercise the object writer.
		bits := u32(value)
		code := [6]u8{0xb8, u8(bits & 0xff), u8((bits >> 8) & 0xff), u8((bits >> 16) & 0xff), u8(bits >> 24), 0xc3}
		made, text_error := machine.create_text(context.allocator, code[:], os.args[2], root)
		if text_error != .None {os.exit(1)}
		text = made
	case "ir":
		reason: ir.Root_Reason
		switch root {
		case .Entry: reason = .Entry
		case .Export: reason = .Export
		case .Dependency: reason = .Dependency
		case .Invalid: os.exit(1)
		}
		module, module_error := ir.create_i32_return(context.allocator, os.args[2], reason, .C, value, {1, 0, 0})
		if module_error != .None {os.exit(1)}
		made, generated, code_error := codegen.emit_i32_return(context.allocator, description, module)
		ir.destroy_module(&module)
		if code_error != .None || generated.text == 0 {os.exit(1)}
		text = made
	case: os.exit(2)
	}
	result, result_error := object.create_coff(context.allocator, description, text)
	machine.destroy_artifact(&text)
	if result_error != .None {os.exit(1)}
	defer object.destroy_artifact(&result)
	info, info_error := object.artifact_info(result)
	if info_error != .None {os.exit(1)}
	bytes := make([]u8, int(info.bytes), context.allocator)
	defer delete(bytes, context.allocator)
	if object.copy_bytes(result, bytes) != .None {os.exit(1)}
	if os.write_entire_file(os.args[3], bytes) != nil {os.exit(1)}
	retained, root_error := object.root_info(result)
	if root_error != .None {os.exit(1)}
	name := make([]u8, int(retained.name_bytes), context.allocator)
	defer delete(name, context.allocator)
	if object.copy_root_name(result, name) != .None {os.exit(1)}
	switch retained.reason {
	case .Entry: os.write_string(os.stdout, "entry\n")
	case .Export: os.write_string(os.stdout, "export\n")
	case .Dependency: os.write_string(os.stdout, "dependency\n")
	case .Invalid: os.exit(1)
	}
	os.write(os.stdout, name)
}
