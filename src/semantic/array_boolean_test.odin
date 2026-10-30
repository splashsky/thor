package semantic

import "core:testing"

import "../source"

@(test)
boolean_array_operators :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	array, _ := artifact_array(artifact, boolean, 2)
	nested, _ := artifact_array(artifact, array, 2)
	if boolean == 0 || array == 0 || nested == 0 {return}
	for typ in ([2]Type_ID{array, nested}) {
		for op in ([5]Binary_Op{.Bit_And, .Bit_Or, .Bit_Xor, .Eq, .Ne}) {
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, op, {type = typ}, {type = typ}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
		}
		for op in ([6]Binary_Op{.Add, .Sub, .Mul, .Quo, .Rem, .And_Not}) {
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, op, {type = typ}, {type = typ}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
			testing.expect_value(t, diagnostics.messages[0].primary.start, u64(8))
			testing.expect_value(t, diagnostics.messages[0].primary.end, u64(8))
		}
		for op in ([2]Unary_Op{.Pos, .Neg}) {
			diagnostics: operator_case
			_, count, err := check_unary(artifact, op, {type = typ}, source.Span{1, 8, 10}, "a", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
		}
		diagnostics: operator_case
		result, count, err := check_unary(artifact, .Complement, {type = typ}, {1, 8, 10}, "a", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
		testing.expect_value(t, result.type, typ)
	}
}
