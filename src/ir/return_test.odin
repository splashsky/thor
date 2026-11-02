package ir

import "core:mem"
import "core:testing"

import "../source"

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
rooted_i32_return_releases_partial_allocations :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	for limit in 0..<2 {
		state := Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		module, err := create_i32_return(mem.Allocator{failure_allocator_proc, &state}, "entry", .Entry, .C, 0, {1, 0, 0})
		testing.expect_value(t, err, Error.Allocation_Failed)
		testing.expect(t, module == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}

@(test)
rooted_i32_return_owns_name_and_source_location :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	name := [5]u8{'e', 'n', 't', 'r', 'y'}
	module, err := create_i32_return(mem.tracking_allocator(&tracker), string(name[:]), .Entry, .C, -42, source.Span{1, 10, 13})
	if !testing.expect_value(t, err, Error.None) {return}
	name[0] = 'X'
	info, info_error := i32_return_info(module)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info, I32_Return_Info{1, 1, -42, {1, 10, 13}, .Entry, .C, 5})
	actual: [5]u8
	testing.expect_value(t, copy_root_name(module, actual[:]), Error.None)
	testing.expect_value(t, string(actual[:]), "entry")
	short := [2]u8{0xaa, 0xaa}
	testing.expect_value(t, copy_root_name(module, short[:]), Error.Insufficient_Buffer)
	testing.expect_value(t, short, [2]u8{0xaa, 0xaa})
	destroy_module(&module)
	testing.expect(t, module == nil)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
rooted_i32_return_rejects_invalid_input :: proc(t: ^testing.T) {
	valid := source.Span{1, 0, 0}
	_, err := create_i32_return(mem.Allocator{}, "f", .Entry, .C, 0, valid)
	testing.expect_value(t, err, Error.Invalid_Allocator)
	_, err = create_i32_return(mem.nil_allocator(), "f", .Entry, .C, 0, valid)
	testing.expect_value(t, err, Error.Allocation_Failed)
	_, err = create_i32_return(context.allocator, "", .Entry, .C, 0, valid)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_i32_return(context.allocator, "a\x00b", .Entry, .C, 0, valid)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_i32_return(context.allocator, "f", .Invalid, .C, 0, valid)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_i32_return(context.allocator, "f", .Entry, .Invalid, 0, valid)
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_i32_return(context.allocator, "f", .Entry, .C, 0, source.Span{0, 0, 0})
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = create_i32_return(context.allocator, "f", .Entry, .C, 0, source.Span{1, 2, 1})
	testing.expect_value(t, err, Error.Invalid_Input)
	_, err = i32_return_info(nil)
	testing.expect_value(t, err, Error.Invalid_Module)
	testing.expect_value(t, copy_root_name(nil, nil), Error.Invalid_Module)
}

@(test)
rooted_i32_call_retains_dependency_and_releases_storage :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	name := [4]u8{'r', 'o', 'o', 't'}
	callee := [6]u8{'c', 'a', 'l', 'l', 'e', 'e'}
	module, error := create_i32_call(allocator, string(name[:]), string(callee[:]), .Export, .C, {1, 4, 9})
	if !testing.expect_value(t, error, Error.None) {return}
	name[0], callee[0] = 'X', 'X'
	info, info_error := i32_call_info(module)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info, I32_Call_Info{1, 1, {1, 4, 9}, .Export, .C, 4, 6})
	root, target: [16]u8
	testing.expect_value(t, copy_root_name(module, root[:]), Error.None)
	testing.expect_value(t, copy_callee_name(module, target[:]), Error.None)
	testing.expect_value(t, string(root[:4]), "root")
	testing.expect_value(t, string(target[:6]), "callee")
	short := [2]u8{0xaa, 0xaa}
	testing.expect_value(t, copy_callee_name(module, short[:]), Error.Insufficient_Buffer)
	testing.expect_value(t, short, [2]u8{0xaa, 0xaa})
	_, wrong_kind := i32_return_info(module)
	testing.expect_value(t, wrong_kind, Error.Invalid_Module)
	destroy_module(&module)
	testing.expect_value(t, len(tracker.allocation_map), 0)
	for limit in 0..<3 {
		state := Failure_Allocator{allocator, limit}
		failed, fail_error := create_i32_call(mem.Allocator{failure_allocator_proc, &state}, "root", "callee", .Entry, .C, {1, 0, 0})
		testing.expect_value(t, fail_error, Error.Allocation_Failed)
		testing.expect(t, failed == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}

@(test)
rooted_i32_call_rejects_invalid_inputs :: proc(t: ^testing.T) {
	span := source.Span{1, 0, 0}
	_, same := create_i32_call(context.allocator, "root", "root", .Entry, .C, span)
	testing.expect_value(t, same, Error.Invalid_Input)
	_, empty := create_i32_call(context.allocator, "root", "", .Entry, .C, span)
	testing.expect_value(t, empty, Error.Invalid_Input)
	_, nul := create_i32_call(context.allocator, "root", "bad\x00name", .Entry, .C, span)
	testing.expect_value(t, nul, Error.Invalid_Input)
	_, invalid := create_i32_call(context.allocator, "root", "callee", .Entry, .Invalid, span)
	testing.expect_value(t, invalid, Error.Invalid_Input)
	_, location := create_i32_call(context.allocator, "root", "callee", .Entry, .C, {0, 0, 0})
	testing.expect_value(t, location, Error.Invalid_Input)
	module, error := create_i32_return(context.allocator, "root", .Entry, .C, 0, span)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_module(&module)
	_, wrong_kind := i32_call_info(module)
	testing.expect_value(t, wrong_kind, Error.Invalid_Module)
	testing.expect_value(t, copy_callee_name(module, nil), Error.Invalid_Module)
}

@(test)
void_return_is_distinct_owned_and_failure_atomic :: proc(t: ^testing.T) {
	_, nil_info := void_return_info(nil)
	testing.expect_value(t, nil_info, Error.Invalid_Module)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	name := [4]u8{'v', 'o', 'i', 'd'}
	module, error := create_void_return(allocator, string(name[:]), .Export, .C, {1, 4, 6})
	if !testing.expect_value(t, error, Error.None) {return}
	name[0] = 'X'
	info, info_error := void_return_info(module)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info, Void_Return_Info{1, {1, 4, 6}, .Export, .C, 4})
	_, wrong_i32 := i32_return_info(module)
	_, wrong_call := i32_call_info(module)
	testing.expect_value(t, wrong_i32, Error.Invalid_Module)
	testing.expect_value(t, wrong_call, Error.Invalid_Module)
	name_out: [4]u8
	testing.expect_value(t, copy_root_name(module, name_out[:]), Error.None)
	testing.expect_value(t, string(name_out[:]), "void")
	destroy_module(&module)
	for limit in 0..<2 {
		state := Failure_Allocator{allocator, limit}
		failed, fail_error := create_void_return(mem.Allocator{failure_allocator_proc, &state}, "f", .Entry, .C, {1, 0, 0})
		testing.expect_value(t, fail_error, Error.Allocation_Failed)
		testing.expect(t, failed == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
	_, invalid := create_void_return(allocator, "f", .Invalid, .C, {1, 0, 0})
	testing.expect_value(t, invalid, Error.Invalid_Input)
	_, invalid = create_void_return(allocator, "f", .Entry, .C, {0, 0, 0})
	testing.expect_value(t, invalid, Error.Invalid_Input)
	i32_module, i32_error := create_i32_return(allocator, "value", .Export, .C, 0, {1, 0, 1})
	if testing.expect_value(t, i32_error, Error.None) {
		_, wrong_void := void_return_info(i32_module)
		testing.expect_value(t, wrong_void, Error.Invalid_Module)
	}
	destroy_module(&i32_module)
	call_module, call_error := create_i32_call(allocator, "caller", "callee", .Export, .C, {1, 0, 1})
	if testing.expect_value(t, call_error, Error.None) {
		_, wrong_void := void_return_info(call_module)
		testing.expect_value(t, wrong_void, Error.Invalid_Module)
	}
	destroy_module(&call_module)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
void_call_owns_dependency_and_has_no_value :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	allocator := mem.tracking_allocator(&tracker)
	module, error := create_void_call(allocator, "caller", "callee", .Export, .C, {1, 2, 5})
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := void_call_info(module)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info, Void_Call_Info{1, {1, 2, 5}, .Export, .C, 6, 6})
	_, wrong_i32 := i32_call_info(module)
	_, wrong_leaf := void_return_info(module)
	testing.expect_value(t, wrong_i32, Error.Invalid_Module)
	testing.expect_value(t, wrong_leaf, Error.Invalid_Module)
	name: [6]u8
	testing.expect_value(t, copy_callee_name(module, name[:]), Error.None)
	testing.expect_value(t, string(name[:]), "callee")
	destroy_module(&module)
	for limit in 0..<3 {
		state := Failure_Allocator{allocator, limit}
		failed, fail_error := create_void_call(mem.Allocator{failure_allocator_proc, &state}, "caller", "callee", .Entry, .C, {1, 0, 0})
		testing.expect_value(t, fail_error, Error.Allocation_Failed)
		testing.expect(t, failed == nil)
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}
