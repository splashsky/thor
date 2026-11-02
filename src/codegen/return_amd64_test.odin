package codegen

import "core:mem"
import "core:testing"

import "../ir"
import "../machine"
import "../target"

@(private="package")
return_target :: proc() -> target.Description {
	return target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
}

@(test)
amd64_i32_return_encodes_exact_bytes_and_roots :: proc(t: ^testing.T) {
	cases := [?]struct {value: i32, reason: ir.Root_Reason, expected_root: machine.Root_Reason, code: [6]u8}{
		{0, .Entry, .Entry, {0xb8, 0, 0, 0, 0, 0xc3}},
		{42, .Entry, .Entry, {0xb8, 0x2a, 0, 0, 0, 0xc3}},
		{-1, .Export, .Export, {0xb8, 0xff, 0xff, 0xff, 0xff, 0xc3}},
		{0x12345678, .Export, .Export, {0xb8, 0x78, 0x56, 0x34, 0x12, 0xc3}},
		{min(i32), .Entry, .Entry, {0xb8, 0, 0, 0, 0x80, 0xc3}},
		{7, .Dependency, .Dependency, {0xb8, 7, 0, 0, 0, 0xc3}},
		{42, .Entry_Export, .Entry_Export, {0xb8, 0x2a, 0, 0, 0, 0xc3}},
	}
	for item in cases {
		module, module_error := ir.create_i32_return(context.allocator, "long_symbol_name", item.reason, .C, item.value, {1, 0, 1})
		if !testing.expect_value(t, module_error, ir.Error.None) {continue}
		artifact, result, err := emit_i32_return(context.allocator, return_target(), module)
		ir.destroy_module(&module)
		if !testing.expect_value(t, err, Error.None) {continue}
		info, info_error := machine.text_info(artifact)
		testing.expect_value(t, info_error, machine.Error.None)
		testing.expect_value(t, result.text, info.section)
		testing.expect_value(t, info.root, item.expected_root)
		code: [6]u8
		name: [16]u8
		testing.expect_value(t, machine.copy_text(artifact, info.section, code[:]), machine.Error.None)
		testing.expect_value(t, code, item.code)
		testing.expect_value(t, machine.copy_symbol_name(artifact, info.symbol, name[:]), machine.Error.None)
		testing.expect_value(t, string(name[:]), "long_symbol_name")
		machine.destroy_artifact(&artifact)
	}
}

@(private="package")
Failure_Allocator :: struct {
	backing: mem.Allocator,
	remaining: int,
}

@(private="package")
failure_allocator_proc :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	state := (^Failure_Allocator)(data)
	if mode == .Alloc || mode == .Alloc_Non_Zeroed {
		if state.remaining == 0 {return nil, .Out_Of_Memory}
		state.remaining -= 1
	}
	return state.backing.procedure(state.backing.data, mode, size, alignment, old_memory, old_size, loc)
}

@(test)
amd64_i32_call_preserves_combined_root :: proc(t: ^testing.T) {
	module, module_error := ir.create_i32_call(context.allocator, "caller", "callee", .Entry_Export, .C, {1, 0, 1})
	if !testing.expect_value(t, module_error, ir.Error.None) {return}
	defer ir.destroy_module(&module)
	text, _, error := emit_i32_call(context.allocator, return_target(), module)
	if !testing.expect_value(t, error, Error.None) {return}
	defer machine.destroy_artifact(&text)
	info, info_error := machine.text_info(text)
	testing.expect_value(t, info_error, machine.Error.None)
	testing.expect_value(t, info.root, machine.Root_Reason.Entry_Export)
	testing.expect_value(t, info.external_count, u32(1))
	testing.expect_value(t, info.fixup_count, u32(1))
}

@(test)
amd64_i32_return_fails_closed_and_releases_partial_output :: proc(t: ^testing.T) {
	module, module_error := ir.create_i32_return(context.allocator, "entry", .Entry, .C, 1, {1, 0, 0})
	if !testing.expect_value(t, module_error, ir.Error.None) {return}
	defer ir.destroy_module(&module)
	_, _, err := emit_i32_return(mem.Allocator{}, return_target(), module)
	testing.expect_value(t, err, Error.Invalid_Allocator)
	_, _, err = emit_i32_return(context.allocator, return_target(), nil)
	testing.expect_value(t, err, Error.Invalid_Module)
	wrong := return_target()
	wrong.abi = "sysv"
	_, _, err = emit_i32_return(context.allocator, wrong, module)
	testing.expect_value(t, err, Error.Invalid_Target)
	wrong = return_target()
	wrong.byte_order = .Big
	_, _, err = emit_i32_return(context.allocator, wrong, module)
	testing.expect_value(t, err, Error.Invalid_Target)
	wrong = return_target()
	wrong.architecture = "arm64"
	_, _, err = emit_i32_return(context.allocator, wrong, module)
	testing.expect_value(t, err, Error.Invalid_Target)
	wrong = return_target()
	wrong.pointer_bits = 32
	_, _, err = emit_i32_return(context.allocator, wrong, module)
	testing.expect_value(t, err, Error.Invalid_Target)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	for limit in 0..<4 {
		state := Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		artifact, _, result := emit_i32_return(mem.Allocator{failure_allocator_proc, &state}, return_target(), module)
		testing.expect_value(t, result, Error.Allocation_Failed)
		testing.expect(t, artifact == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}

@(test)
amd64_i32_call_emits_dependency_and_unwind :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	module, module_error := ir.create_i32_call(context.allocator, "caller", "callee", .Export, .C, {1, 0, 1})
	if !testing.expect_value(t, module_error, ir.Error.None) {return}
	wrong := return_target()
	wrong.abi = "sysv"
	_, _, target_error := emit_i32_call(context.allocator, wrong, module)
	testing.expect_value(t, target_error, Error.Invalid_Target)
	_, _, invalid_error := emit_i32_call(context.allocator, return_target(), nil)
	testing.expect_value(t, invalid_error, Error.Invalid_Module)
	constant, constant_error := ir.create_i32_return(context.allocator, "constant", .Export, .C, 1, {1, 0, 1})
	if testing.expect_value(t, constant_error, ir.Error.None) {
		_, _, kind_error := emit_i32_call(context.allocator, return_target(), constant)
		testing.expect_value(t, kind_error, Error.Invalid_Module)
		ir.destroy_module(&constant)
	}
	for limit in 0..<8 {
		state := Failure_Allocator{allocator, limit}
		failed, _, error := emit_i32_call(mem.Allocator{failure_allocator_proc, &state}, return_target(), module)
		testing.expect_value(t, error, Error.Allocation_Failed)
		testing.expect(t, failed == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
	artifact, result, error := emit_i32_call(allocator, return_target(), module)
	ir.destroy_module(&module)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := machine.text_info(artifact)
	testing.expect_value(t, info_error, machine.Error.None)
	testing.expect_value(t, result.text, info.section)
	testing.expect_value(t, info.root, machine.Root_Reason.Export)
	testing.expect_value(t, info.external_count, u32(1))
	testing.expect_value(t, info.fixup_count, u32(1))
	testing.expect_value(t, info.win64_stack, machine.Win64_Stack{4, 4, 40})
	code: [14]u8
	testing.expect_value(t, machine.copy_text(artifact, info.section, code[:]), machine.Error.None)
	testing.expect_value(t, code, [14]u8{0x48, 0x83, 0xec, 0x28, 0xe8, 0, 0, 0, 0, 0x48, 0x83, 0xc4, 0x28, 0xc3})
	fixup, fixup_error := machine.fixup_info(artifact, 0)
	testing.expect_value(t, fixup_error, machine.Error.None)
	testing.expect_value(t, fixup, machine.Fixup{1, 5, 2, 0, .PC_Relative_32})
	name: [6]u8
	testing.expect_value(t, machine.copy_symbol_name(artifact, 2, name[:]), machine.Error.None)
	testing.expect_value(t, string(name[:]), "callee")
	machine.destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
amd64_void_return_encodes_leaf_and_preserves_root :: proc(t: ^testing.T) {
	for item in ([?]struct {reason: ir.Root_Reason, expected: machine.Root_Reason}{
		{.Entry, .Entry}, {.Export, .Export}, {.Entry_Export, .Entry_Export}, {.Dependency, .Dependency},
	}) {
		module, module_error := ir.create_void_return(context.allocator, "quiet", item.reason, .C, {1, 1, 3})
		if !testing.expect_value(t, module_error, ir.Error.None) {continue}
		artifact, _, error := emit_void_return(context.allocator, return_target(), module)
		ir.destroy_module(&module)
		if !testing.expect_value(t, error, Error.None) {continue}
		info, info_error := machine.text_info(artifact)
		testing.expect_value(t, info_error, machine.Error.None)
		testing.expect_value(t, info.root, item.expected)
		testing.expect_value(t, info.external_count, u32(0))
		testing.expect_value(t, info.fixup_count, u32(0))
		testing.expect_value(t, info.win64_stack, machine.Win64_Stack{})
		code: [1]u8
		testing.expect_value(t, machine.copy_text(artifact, info.section, code[:]), machine.Error.None)
		testing.expect_value(t, code, [1]u8{0xc3})
		machine.destroy_artifact(&artifact)
	}
	module, module_error := ir.create_i32_return(context.allocator, "value", .Export, .C, 0, {1, 0, 1})
	if !testing.expect_value(t, module_error, ir.Error.None) {return}
	defer ir.destroy_module(&module)
	_, _, wrong_kind := emit_void_return(context.allocator, return_target(), module)
	testing.expect_value(t, wrong_kind, Error.Invalid_Module)
	wrong := return_target()
	wrong.abi = "sysv"
	_, _, wrong_target := emit_void_return(context.allocator, wrong, module)
	testing.expect_value(t, wrong_target, Error.Invalid_Target)
	void_module, void_error := ir.create_void_return(context.allocator, "quiet", .Export, .C, {1, 0, 1})
	if !testing.expect_value(t, void_error, ir.Error.None) {return}
	defer ir.destroy_module(&void_module)
	_, _, invalid_allocator := emit_void_return(mem.Allocator{}, return_target(), void_module)
	testing.expect_value(t, invalid_allocator, Error.Invalid_Allocator)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	for limit in 0..<4 {
		state := Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		failed, _, error := emit_void_return(mem.Allocator{failure_allocator_proc, &state}, return_target(), void_module)
		testing.expect_value(t, error, Error.Allocation_Failed)
		testing.expect(t, failed == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}

@(test)
amd64_void_call_keeps_fixup_and_unwind :: proc(t: ^testing.T) {
	module, module_error := ir.create_void_call(context.allocator, "caller", "callee", .Export, .C, {1, 2, 5})
	if !testing.expect_value(t, module_error, ir.Error.None) {return}
	defer ir.destroy_module(&module)
	_, _, wrong_kind := emit_i32_call(context.allocator, return_target(), module)
	testing.expect_value(t, wrong_kind, Error.Invalid_Module)
	artifact, _, error := emit_void_call(context.allocator, return_target(), module)
	if !testing.expect_value(t, error, Error.None) {return}
	defer machine.destroy_artifact(&artifact)
	info, info_error := machine.text_info(artifact)
	testing.expect_value(t, info_error, machine.Error.None)
	testing.expect_value(t, info.root, machine.Root_Reason.Export)
	testing.expect_value(t, info.external_count, u32(1))
	testing.expect_value(t, info.fixup_count, u32(1))
	testing.expect_value(t, info.win64_stack, machine.Win64_Stack{4, 4, 40})
	code: [14]u8
	testing.expect_value(t, machine.copy_text(artifact, info.section, code[:]), machine.Error.None)
	testing.expect_value(t, code, [14]u8{0x48, 0x83, 0xec, 0x28, 0xe8, 0, 0, 0, 0, 0x48, 0x83, 0xc4, 0x28, 0xc3})
	fixup, fixup_error := machine.fixup_info(artifact, 0)
	testing.expect_value(t, fixup_error, machine.Error.None)
	testing.expect_value(t, fixup, machine.Fixup{1, 5, 2, 0, .PC_Relative_32})
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	for limit in 0..<8 {
		state := Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		failed, _, failure := emit_void_call(mem.Allocator{failure_allocator_proc, &state}, return_target(), module)
		testing.expect_value(t, failure, Error.Allocation_Failed)
		testing.expect(t, failed == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}
