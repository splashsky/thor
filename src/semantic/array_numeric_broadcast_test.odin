package semantic

import "core:mem"
import "core:testing"

@(test)
typed_numeric_array_broadcast :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	i16, _ := artifact_integer(artifact, true, 16)
	f32, _ := artifact_float(artifact, 32)
	integers, _ := artifact_array(artifact, i32, 2)
	nested, _ := artifact_array(artifact, integers, 2)
	floats, _ := artifact_array(artifact, f32, 2)
	if boolean == 0 || i32 == 0 || i16 == 0 || f32 == 0 || integers == 0 || nested == 0 || floats == 0 {return}
	for typ in ([2]Type_ID{integers, nested}) {
		for op in ([7]Binary_Op{.Add, .Sub, .Mul, .Quo, .Rem, .Bit_And, .Eq}) {
			for reverse in ([2]bool{false, true}) {
				lhs, rhs := Operand{type = typ}, Operand{type = i32}
				if reverse {lhs, rhs = rhs, lhs}
				diagnostics: operator_case
				result, count, err := check_binary_wide(artifact, op, lhs, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "v", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
				testing.expect_value(t, err, Error.None)
				testing.expect_value(t, count, 0)
				if op == .Eq {testing.expect_value(t, result.type, boolean)} else {testing.expect_value(t, result.type, typ)}
			}
		}
	}
	for op in ([2]Binary_Op{.Rem, .Bit_And}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, op, {type = floats}, {type = f32}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "v", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
	}
	mismatch: operator_case
	_, mismatch_count, mismatch_error := check_binary_wide(artifact, .Add, {type = integers}, {type = i16}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "v", operator_description(), scratch, mismatch.messages[:], mismatch.labels[:], mismatch.text[:])
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_count, 1)
}

@(test)
untyped_numeric_nested_array_broadcast :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	f32, _ := artifact_float(artifact, 32)
	ints, _ := artifact_array(artifact, i32, 2)
	nested, _ := artifact_array(artifact, ints, 2)
	floats, _ := artifact_array(artifact, f32, 2)
	nested_floats, _ := artifact_array(artifact, floats, 2)
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	if boolean == 0 || nested == 0 || nested_floats == 0 || one.constant == 0 {return}
	for op in ([3]Binary_Op{.Add, .Bit_And, .Eq}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, op, {type = nested}, one, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "1", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
	}
	ordered: operator_case
	_, ordered_count, ordered_error := check_binary_wide(artifact, .Lt, {type = nested}, one, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "1", operator_description(), scratch, ordered.messages[:], ordered.labels[:], ordered.text[:])
	testing.expect_value(t, ordered_error, Error.None)
	testing.expect_value(t, ordered_count, 1)
	testing.expect_value(t, ordered.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types '[2][2]i32' and '[2][2]i32'.")
	for op in ([2]Binary_Op{.Rem, .Bit_And}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, op, {type = nested_floats}, one, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "1", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
	}
}
