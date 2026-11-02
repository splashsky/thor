package object

import "core:mem"
import "core:testing"

import "../machine"
import "../target"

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
coff_releases_partial_allocations :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	code := [?]u8{0xc3}
	input, err := machine.create_text(context.allocator, code[:], "entry", .Entry)
	if !testing.expect_value(t, err, machine.Error.None) {return}
	defer machine.destroy_artifact(&input)
	for limit in 0..<2 {
		state := Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		artifact, result := create_coff(mem.Allocator{failure_allocator_proc, &state}, coff_test_target(), input)
		testing.expect_value(t, result, Error.Allocation_Failed)
		testing.expect(t, artifact == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}

@(private="package")
coff_test_target :: proc() -> target.Description {
	return target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
}

@(test)
coff_serializes_text_and_entry_symbol :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	code := [?]u8{0xb8, 0x2a, 0, 0, 0, 0xc3}
	input, input_error := machine.create_text(allocator, code[:], "entry", .Entry)
	if !testing.expect_value(t, input_error, machine.Error.None) {return}
	artifact, err := create_coff(allocator, coff_test_target(), input)
	if !testing.expect_value(t, err, Error.None) {machine.destroy_artifact(&input); return}
	machine.destroy_artifact(&input)
	info, info_error := artifact_info(artifact)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info, Info{COFF, 94})
	actual: [94]u8
	testing.expect_value(t, copy_bytes(artifact, actual[:]), Error.None)
	expected := [?]u8{
		0x64, 0x86, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x48, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00,
		0x00, 0x00, 0x00, 0x00, 0x2e, 0x74, 0x65, 0x78, 0x74, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
		0x00, 0x00, 0x00, 0x00, 0x06, 0x00, 0x00, 0x00, 0x40, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
		0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x20, 0x00, 0x50, 0x60, 0x00, 0x00, 0x00, 0x00,
		0xb8, 0x2a, 0x00, 0x00, 0x00, 0xc3, 0x00, 0x00, 0x65, 0x6e, 0x74, 0x72, 0x79, 0x00, 0x00, 0x00,
		0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x20, 0x00, 0x02, 0x00, 0x04, 0x00, 0x00, 0x00,
	}
	testing.expect_value(t, actual, expected)
	short := [2]u8{0xaa, 0xaa}
	testing.expect_value(t, copy_bytes(artifact, short[:]), Error.Insufficient_Buffer)
	testing.expect_value(t, short, [2]u8{0xaa, 0xaa})
	destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
coff_long_symbol_names_use_the_string_table :: proc(t: ^testing.T) {
	code := [?]u8{0xc3}
	input, input_error := machine.create_text(context.allocator, code[:], "long_symbol_name", .Export)
	if !testing.expect_value(t, input_error, machine.Error.None) {return}
	defer machine.destroy_artifact(&input)
	artifact, err := create_coff(context.allocator, coff_test_target(), input)
	if !testing.expect_value(t, err, Error.None) {return}
	defer destroy_artifact(&artifact)
	info, _ := artifact_info(artifact)
	bytes := make([]u8, int(info.bytes), context.allocator)
	defer delete(bytes, context.allocator)
	testing.expect_value(t, copy_bytes(artifact, bytes), Error.None)
	// Raw code starts at 64; the symbol table is padded to byte 68.
	expected_name_ref := [8]u8{0, 0, 0, 0, 4, 0, 0, 0}
	for i in 0..<len(expected_name_ref) {testing.expect_value(t, bytes[68 + i], expected_name_ref[i])}
	testing.expect_value(t, string(bytes[90:106]), "long_symbol_name")
	testing.expect_value(t, bytes[106], u8(0))
}

@(test)
coff_preserves_root_reason_and_name_after_input_destruction :: proc(t: ^testing.T) {
	cases := [?]struct {name: string, reason: machine.Root_Reason}{
		{"entry", .Entry},
		{"eight888", .Export},
		{"long_export_symbol", .Export},
		{"long_entry_symbol", .Entry},
		{"called_symbol", .Dependency},
		{"both", .Entry_Export},
	}
	code := [?]u8{0xc3}
	for item in cases {
		input, input_error := machine.create_text(context.allocator, code[:], item.name, item.reason)
		if !testing.expect_value(t, input_error, machine.Error.None) {continue}
		artifact, err := create_coff(context.allocator, coff_test_target(), input)
		machine.destroy_artifact(&input)
		if !testing.expect_value(t, err, Error.None) {continue}
		root, root_error := root_info(artifact)
		testing.expect_value(t, root_error, Error.None)
		testing.expect_value(t, root.reason, item.reason)
		testing.expect_value(t, root.name_bytes, u32(len(item.name)))
		name: [64]u8
		testing.expect_value(t, copy_root_name(artifact, name[:]), Error.None)
		testing.expect_value(t, string(name[:root.name_bytes]), item.name)
		short := [2]u8{0xaa, 0xaa}
		testing.expect_value(t, copy_root_name(artifact, short[:]), Error.Insufficient_Buffer)
		testing.expect_value(t, short, [2]u8{0xaa, 0xaa})
		destroy_artifact(&artifact)
	}
	_, err := root_info(nil)
	testing.expect_value(t, err, Error.Invalid_Artifact)
	testing.expect_value(t, copy_root_name(nil, nil), Error.Invalid_Artifact)
}

@(test)
coff_rejects_incompatible_targets_and_invalid_input :: proc(t: ^testing.T) {
	code := [?]u8{0xc3}
	input, input_error := machine.create_text(context.allocator, code[:], "entry", .Entry)
	if !testing.expect_value(t, input_error, machine.Error.None) {return}
	defer machine.destroy_artifact(&input)
	_, err := create_coff(mem.Allocator{}, coff_test_target(), input)
	testing.expect_value(t, err, Error.Invalid_Allocator)
	_, err = create_coff(mem.nil_allocator(), coff_test_target(), input)
	testing.expect_value(t, err, Error.Allocation_Failed)
	wrong := coff_test_target()
	wrong.byte_order = .Big
	_, err = create_coff(context.allocator, wrong, input)
	testing.expect_value(t, err, Error.Invalid_Target)
	wrong = coff_test_target()
	wrong.architecture = "arm64"
	_, err = create_coff(context.allocator, wrong, input)
	testing.expect_value(t, err, Error.Invalid_Target)
	_, err = create_coff(context.allocator, coff_test_target(), nil)
	testing.expect_value(t, err, Error.Invalid_Artifact)
}

@(private="package")
expect_bytes :: proc(t: ^testing.T, actual, expected: []u8) {
	if !testing.expect_value(t, len(actual), len(expected)) {return}
	for i in 0..<len(actual) {testing.expect_value(t, actual[i], expected[i])}
}

@(test)
coff_serializes_external_relative_fixups :: proc(t: ^testing.T) {
	code := [10]u8{0xe8, 0, 0, 0, 0, 0xe8, 0, 0, 0, 0}
	names := [2]string{"callee", "long_external"}
	fixups := [2]machine.Fixup{{1, 1, 2, -1, .PC_Relative_32}, {1, 6, 3, 5, .PC_Relative_32}}
	input, input_error := machine.create_text_with_externals(context.allocator, code[:], "entry_name", .Export, names[:], fixups[:])
	if !testing.expect_value(t, input_error, machine.Error.None) {return}
	artifact, error := create_coff(context.allocator, coff_test_target(), input)
	machine.destroy_artifact(&input)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	info, _ := artifact_info(artifact)
	bytes := make([]u8, int(info.bytes), context.allocator)
	defer delete(bytes, context.allocator)
	if !testing.expect_value(t, copy_bytes(artifact, bytes), Error.None) {return}
	// Code begins at 64, two ten-byte relocations begin at 74, and
	// the three-symbol table starts at the next four-byte boundary, 96.
	expect_bytes(t, bytes[8:12], []u8{96, 0, 0, 0})
	expect_bytes(t, bytes[12:16], []u8{3, 0, 0, 0})
	expect_bytes(t, bytes[44:48], []u8{74, 0, 0, 0})
	expect_bytes(t, bytes[52:54], []u8{2, 0})
	expect_bytes(t, bytes[65:69], []u8{255, 255, 255, 255})
	expect_bytes(t, bytes[70:74], []u8{5, 0, 0, 0})
	expect_bytes(t, bytes[74:84], []u8{1, 0, 0, 0, 1, 0, 0, 0, 4, 0})
	expect_bytes(t, bytes[84:94], []u8{6, 0, 0, 0, 2, 0, 0, 0, 4, 0})
	expect_bytes(t, bytes[96:104], []u8{0, 0, 0, 0, 4, 0, 0, 0})
	testing.expect_value(t, string(bytes[114:120]), "callee")
	expect_bytes(t, bytes[126:132], []u8{0, 0, 0, 0, 2, 0})
	expect_bytes(t, bytes[132:140], []u8{0, 0, 0, 0, 15, 0, 0, 0})
	testing.expect_value(t, string(bytes[154:164]), "entry_name")
	testing.expect_value(t, string(bytes[165:178]), "long_external")
	root, root_error := root_info(artifact)
	testing.expect_value(t, root_error, Error.None)
	testing.expect_value(t, root.reason, machine.Root_Reason.Export)
}

@(test)
coff_serializes_win64_stack_unwind :: proc(t: ^testing.T) {
	code := [14]u8{0x48, 0x83, 0xec, 0x28, 0xe8, 0, 0, 0, 0, 0x48, 0x83, 0xc4, 0x28, 0xc3}
	names := [1]string{"callee"}
	fixups := [1]machine.Fixup{{1, 5, 2, 0, .PC_Relative_32}}
	stack := machine.Win64_Stack{4, 4, 40}
	input, input_error := machine.create_text_with_externals(context.allocator, code[:], "entry", .Export, names[:], fixups[:], stack)
	if !testing.expect_value(t, input_error, machine.Error.None) {return}
	artifact, error := create_coff(context.allocator, coff_test_target(), input)
	machine.destroy_artifact(&input)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	info, _ := artifact_info(artifact)
	testing.expect_value(t, info.bytes, u32(278))
	bytes := make([]u8, int(info.bytes), context.allocator)
	defer delete(bytes, context.allocator)
	if !testing.expect_value(t, copy_bytes(artifact, bytes), Error.None) {return}
	expect_bytes(t, bytes[2:4], []u8{3, 0})
	expect_bytes(t, bytes[8:16], []u8{220, 0, 0, 0, 3, 0, 0, 0})
	expect_bytes(t, bytes[40:48], []u8{144, 0, 0, 0, 158, 0, 0, 0})
	testing.expect_value(t, string(bytes[60:66]), ".xdata")
	expect_bytes(t, bytes[76:84], []u8{8, 0, 0, 0, 168, 0, 0, 0})
	testing.expect_value(t, string(bytes[100:106]), ".pdata")
	expect_bytes(t, bytes[116:128], []u8{12, 0, 0, 0, 176, 0, 0, 0, 188, 0, 0, 0})
	expect_bytes(t, bytes[132:134], []u8{3, 0})
	expect_bytes(t, bytes[168:176], []u8{1, 4, 1, 0, 4, 0x42, 0, 0})
	expect_bytes(t, bytes[176:188], []u8{0, 0, 0, 0, 14, 0, 0, 0, 0, 0, 0, 0})
	expect_bytes(t, bytes[188:198], []u8{0, 0, 0, 0, 0, 0, 0, 0, 3, 0})
	expect_bytes(t, bytes[198:208], []u8{4, 0, 0, 0, 0, 0, 0, 0, 3, 0})
	expect_bytes(t, bytes[208:218], []u8{8, 0, 0, 0, 2, 0, 0, 0, 3, 0})
	testing.expect_value(t, string(bytes[256:262]), ".xdata")
	expect_bytes(t, bytes[268:274], []u8{2, 0, 0, 0, 3, 0})
}
