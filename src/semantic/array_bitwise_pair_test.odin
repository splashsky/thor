package semantic

import "core:mem"
import "core:testing"

@(test)
array_bitwise_pairs_follow_leaf_domains :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	f32, _ := artifact_float(artifact, 32)
	enumeration := operator_enum(t, artifact, "0", "3")
	low := operator_const(t, artifact, 0, "0")
	high := operator_const(t, artifact, 0, "3")
	bits, bits_error := artifact_bit_set(artifact, 0, 0, low, high, false, operator_description(), scratch)
	ints, _ := artifact_array(artifact, i32, 2)
	nested, _ := artifact_array(artifact, ints, 2)
	enums, _ := artifact_array(artifact, enumeration, 2)
	sets, _ := artifact_array(artifact, bits, 2)
	float_array, _ := artifact_array(artifact, f32, 2)
	if boolean == 0 || nested == 0 || enums == 0 || sets == 0 || float_array == 0 || bits_error != .None {return}
	for typ in ([3]Type_ID{nested, enums, sets}) {
		for op in ([4]Binary_Op{.Bit_And, .Bit_Or, .Bit_Xor, .And_Not}) {
			diagnostics: operator_case
			result, count, err := check_binary_wide(artifact, op, {type = typ}, {type = typ}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
			testing.expect_value(t, result.type, typ)
		}
	}
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .And_Not, {type = float_array}, {type = float_array}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '&~' is only allowed with integers and bit sets")
}

@(test)
array_enum_and_bitset_scalar_broadcast :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	enumeration := operator_enum(t, artifact, "0", "3")
	low := operator_const(t, artifact, 0, "0")
	high := operator_const(t, artifact, 0, "3")
	bits, bits_error := artifact_bit_set(artifact, 0, 0, low, high, false, operator_description(), scratch)
	enums, _ := artifact_array(artifact, enumeration, 2)
	sets, _ := artifact_array(artifact, bits, 2)
	if boolean == 0 || enums == 0 || sets == 0 || bits_error != .None {return}
	for pair in ([2][2]Type_ID{{enums, enumeration}, {sets, bits}}) {
		for op in ([4]Binary_Op{.Add, .Sub, .Bit_And, .Eq}) {
			for reverse in ([2]bool{false, true}) {
				lhs, rhs := Operand{type = pair[0]}, Operand{type = pair[1]}
				if reverse {lhs, rhs = rhs, lhs}
				diagnostics: operator_case
				_, count, err := check_binary_wide(artifact, op, lhs, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
				testing.expect_value(t, err, Error.None)
				testing.expect_value(t, count, 0)
			}
		}
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Rem, {type = pair[0]}, {type = pair[1]}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
	}
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Mul, {type = sets}, {type = bits}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '*' is not allowed with bit sets")
}
