package semantic

import "core:mem"
import "core:testing"

@(test)
boolean_array_broadcast :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	sized, _ := artifact_boolean(artifact, 32)
	array, _ := artifact_array(artifact, boolean, 2)
	nested, _ := artifact_array(artifact, array, 2)
	truth, _ := artifact_constant_boolean(artifact, 0, "true")
	if boolean == 0 || sized == 0 || array == 0 || nested == 0 || truth == 0 {return}
	scalars := [?]Operand{{constant = truth}, {type = boolean}, {type = boolean, boolean_result = true}}
	for typ in ([2]Type_ID{array, nested}) {
		for scalar in scalars {
			for op in ([5]Binary_Op{.Bit_And, .Bit_Or, .Bit_Xor, .Eq, .Ne}) {
				for reverse in ([2]bool{false, true}) {
					lhs, rhs := Operand{type = typ}, scalar
					if reverse {lhs, rhs = rhs, lhs}
					diagnostics: operator_case
					result, count, err := check_binary_wide(artifact, op, lhs, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
					testing.expect_value(t, err, Error.None)
					testing.expect_value(t, count, 0)
					if op == .Eq || op == .Ne {
						testing.expect_value(t, result.type, boolean)
					} else {
						testing.expect_value(t, result.type, typ)
					}
				}
			}
		}
		for op in ([3]Binary_Op{.Add, .Rem, .And_Not}) {
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, op, {type = typ}, {constant = truth}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "true", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
		}
	}
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Bit_And, {type = array}, {type = sized}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	ordered: operator_case
	_, ordered_count, ordered_error := check_binary_wide(artifact, .Lt, {type = array}, {type = boolean}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, ordered.messages[:], ordered.labels[:], ordered.text[:])
	testing.expect_value(t, ordered_error, Error.None)
	testing.expect_value(t, ordered_count, 1)
	testing.expect_value(t, ordered.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types '[2]bool' and 'bool'.")
}
