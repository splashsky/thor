package machine

import "core:mem"
import "core:testing"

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
text_artifact_releases_partial_allocations :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	code := [?]u8{0xc3}
	for limit in 0..<3 {
		state := Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		artifact, err := create_text(mem.Allocator{failure_allocator_proc, &state}, code[:], "entry", .Entry)
		testing.expect_value(t, err, Error.Allocation_Failed)
		testing.expect(t, artifact == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}

@(test)
text_artifact_owns_bytes_and_retention_reason :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	code := [3]u8{0x31, 0xc0, 0xc3}
	name := [5]u8{'e', 'n', 't', 'r', 'y'}
	artifact, err := create_text(allocator, code[:], string(name[:]), .Entry)
	if !testing.expect_value(t, err, Error.None) {return}
	code[0], name[0] = 0xff, 'X'
	info, info_error := text_info(artifact)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info, Text_Info{1, 1, 3, 5, .Entry, 0, 0, {}})
	actual_code: [3]u8
	actual_name: [5]u8
	testing.expect_value(t, copy_text(artifact, info.section, actual_code[:]), Error.None)
	testing.expect_value(t, copy_symbol_name(artifact, info.symbol, actual_name[:]), Error.None)
	testing.expect_value(t, actual_code, [3]u8{0x31, 0xc0, 0xc3})
	testing.expect_value(t, string(actual_name[:]), "entry")
	short := [2]u8{0xaa, 0xaa}
	testing.expect_value(t, copy_text(artifact, info.section, short[:]), Error.Insufficient_Buffer)
	testing.expect_value(t, short, [2]u8{0xaa, 0xaa})
	testing.expect_value(t, copy_symbol_name(artifact, 0, actual_name[:]), Error.Invalid_Input)
	destroy_artifact(&artifact)
	testing.expect(t, artifact == nil)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
text_artifact_rejects_invalid_inputs :: proc(t: ^testing.T) {
	code := [?]u8{0xc3}
	_, err := create_text(mem.Allocator{}, code[:], "entry", .Entry)
	testing.expect_value(t, err, Error.Invalid_Allocator)
	_, err = create_text(mem.nil_allocator(), code[:], "entry", .Entry)
	testing.expect_value(t, err, Error.Allocation_Failed)
	_, err = create_text(context.allocator, nil, "entry", .Entry)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_text(context.allocator, code[:], "", .Entry)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_text(context.allocator, code[:], "a\x00b", .Entry)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_text(context.allocator, code[:], "entry", .Invalid)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = text_info(nil)
	testing.expect_value(t, err, Error.Invalid_Artifact)
}

@(test)
text_artifact_owns_external_names_and_fixups :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	code := [10]u8{0xe8, 0, 0, 0, 0, 0xe8, 0, 0, 0, 0}
	name := [4]u8{'c', 'a', 'l', 'l'}
	externals := [2]string{string(name[:]), "long_external_name"}
	fixups := [2]Fixup{{1, 1, 2, -1, .PC_Relative_32}, {1, 6, 3, 5, .PC_Relative_32}}
	artifact, error := create_text_with_externals(allocator, code[:], "entry", .Entry, externals[:], fixups[:])
	if !testing.expect_value(t, error, Error.None) {return}
	name[0] = 'X'
	code[0] = 0xff
	fixups[0].addend = 99
	info, _ := text_info(artifact)
	testing.expect_value(t, info.external_count, u32(2))
	testing.expect_value(t, info.fixup_count, u32(2))
	size, size_error := external_name_size(artifact, 2)
	testing.expect_value(t, size_error, Error.None)
	testing.expect_value(t, size, u32(4))
	name_buffer: [32]u8
	testing.expect_value(t, copy_symbol_name(artifact, 2, name_buffer[:]), Error.None)
	testing.expect_value(t, string(name_buffer[:size]), "call")
	short := [2]u8{0xaa, 0xaa}
	testing.expect_value(t, copy_symbol_name(artifact, 3, short[:]), Error.Insufficient_Buffer)
	testing.expect_value(t, short, [2]u8{0xaa, 0xaa})
	fixup, fixup_error := fixup_info(artifact, 0)
	testing.expect_value(t, fixup_error, Error.None)
	testing.expect_value(t, fixup, Fixup{1, 1, 2, -1, .PC_Relative_32})
	_, invalid_fixup := fixup_info(artifact, 2)
	testing.expect_value(t, invalid_fixup, Error.Invalid_Input)
	_, invalid_symbol := external_name_size(artifact, 1)
	testing.expect_value(t, invalid_symbol, Error.Invalid_Input)
	destroy_artifact(&artifact)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
text_artifact_validates_external_fixups_and_cleanup :: proc(t: ^testing.T) {
	code := [10]u8{0xe8, 0, 0, 0, 0, 0xe8, 0, 0, 0, 0}
	names := [2]string{"callee", "other"}
	fixups := [2]Fixup{{1, 1, 2, 0, .PC_Relative_32}, {1, 6, 3, 0, .PC_Relative_32}}
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	for limit in 0..<7 {
		state := Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		artifact, error := create_text_with_externals(mem.Allocator{failure_allocator_proc, &state}, code[:], "entry", .Entry, names[:], fixups[:])
		testing.expect_value(t, error, Error.Allocation_Failed)
		testing.expect(t, artifact == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
	invalid := [?]Fixup{
		{0, 1, 2, 0, .PC_Relative_32}, {1, 7, 2, 0, .PC_Relative_32},
		{1, 1, 1, 0, .PC_Relative_32}, {1, 1, 4, 0, .PC_Relative_32},
		{1, 1, 2, i64(max(i32)) + 1, .PC_Relative_32}, {1, 1, 2, 0, .Invalid},
	}
	for bad in invalid {
		one := [1]Fixup{bad}
		_, error := create_text_with_externals(context.allocator, code[:], "entry", .Entry, names[:1], one[:])
		testing.expect_value(t, error, Error.Invalid_Input)
	}
	bad_order := [2]Fixup{{1, 1, 2, 0, .PC_Relative_32}, {1, 3, 3, 0, .PC_Relative_32}}
	_, overlap := create_text_with_externals(context.allocator, code[:], "entry", .Entry, names[:], bad_order[:])
	testing.expect_value(t, overlap, Error.Invalid_Input)
	_, unused := create_text_with_externals(context.allocator, code[:], "entry", .Entry, names[:], fixups[:1])
	testing.expect_value(t, unused, Error.Invalid_Input)
	duplicate := [2]string{"callee", "callee"}
	_, duplicate_error := create_text_with_externals(context.allocator, code[:], "entry", .Entry, duplicate[:], fixups[:])
	testing.expect_value(t, duplicate_error, Error.Invalid_Input)
	code[1] = 1
	_, nonzero := create_text_with_externals(context.allocator, code[:], "entry", .Entry, names[:], fixups[:])
	testing.expect_value(t, nonzero, Error.Invalid_Input)
}

@(test)
text_artifact_validates_win64_stack_metadata :: proc(t: ^testing.T) {
	code := [14]u8{0x48, 0x83, 0xec, 0x28, 0xe8, 0, 0, 0, 0, 0x48, 0x83, 0xc4, 0x28, 0xc3}
	names := [1]string{"callee"}
	fixups := [1]Fixup{{1, 5, 2, 0, .PC_Relative_32}}
	stack := Win64_Stack{4, 4, 40}
	artifact, error := create_text_with_externals(context.allocator, code[:], "root", .Entry, names[:], fixups[:], stack)
	if testing.expect_value(t, error, Error.None) {
		info, info_error := text_info(artifact)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.win64_stack, stack)
		destroy_artifact(&artifact)
	}
	for bad in ([?]Win64_Stack{{4, 4, 0}, {0, 0, 40}, {4, 5, 40}, {15, 4, 40}, {4, 4, 7}, {4, 4, 41}, {4, 4, 136}}) {
		_, bad_error := create_text_with_externals(context.allocator, code[:], "root", .Entry, names[:], fixups[:], bad)
		testing.expect_value(t, bad_error, Error.Invalid_Input)
	}
}
