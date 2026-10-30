package semantic

import "core:testing"
import "core:mem"

@(test)
float_array_remainder_is_rejected :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	f32, _ := artifact_float(artifact, 32)
	i32, _ := artifact_integer(artifact, true, 32)
	floats, _ := artifact_array(artifact, f32, 2)
	nested, _ := artifact_array(artifact, floats, 2)
	integers, _ := artifact_array(artifact, i32, 2)
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	if boolean == 0 || floats == 0 || nested == 0 || integers == 0 || one.constant == 0 {return}
	for typ in ([2]Type_ID{floats, nested}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Rem, {type = typ}, {type = typ}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
		testing.expect_value(t, diagnostics.messages[0].primary.end, u64(8))
	}
	for reverse in ([2]bool{false, true}) {
		lhs, rhs := Operand{type = floats}, one
		if reverse {lhs, rhs = rhs, lhs}
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Rem, lhs, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "1", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
	}
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Rem, {type = integers}, {type = integers}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 0)
	huge := Operand{constant = operator_const(t, artifact, 0, "100000000000000000000000000000000000000000000000000")}
	overflow_diagnostics: operator_case
	_, overflow_count, overflow_error := check_binary_wide(artifact, .Rem, {type = floats}, huge, boolean, {1, 8, 9}, {1, 5, 14}, {1, 5, 6}, {1, 10, 14}, "a", "1e50", operator_description(), scratch, overflow_diagnostics.messages[:], overflow_diagnostics.labels[:], overflow_diagnostics.text[:])
	testing.expect_value(t, overflow_error, Error.None)
	testing.expect_value(t, overflow_count, 1)
	testing.expect_value(t, overflow_diagnostics.messages[0].message, "Cannot convert untyped value '1e50' to '[2]f32' from 'untyped integer'")
	limited_bytes: [1]u8
	limited_arena: mem.Arena
	mem.arena_init(&limited_arena, limited_bytes[:])
	limited := mem.arena_allocator(&limited_arena)
	limited_diagnostics: operator_case
	_, limited_count, limited_error := check_binary_wide(artifact, .Rem, {type = floats}, huge, boolean, {1, 8, 9}, {1, 5, 14}, {1, 5, 6}, {1, 10, 14}, "a", "1e50", operator_description(), limited, limited_diagnostics.messages[:], limited_diagnostics.labels[:], limited_diagnostics.text[:])
	testing.expect_value(t, limited_error, Error.Exhausted)
	testing.expect_value(t, limited_count, 0)
}
