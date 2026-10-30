package semantic

import "core:testing"

@(test)
float_array_remainder_is_rejected :: proc(t: ^testing.T) {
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
		_, count, err := check_binary_wide(artifact, .Rem, {type = typ}, {type = typ}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
		testing.expect_value(t, diagnostics.messages[0].primary.end, u64(8))
	}
	for reverse in ([2]bool{false, true}) {
		lhs, rhs := Operand{type = floats}, one
		if reverse {lhs, rhs = rhs, lhs}
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Rem, lhs, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "1", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
	}
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Rem, {type = integers}, {type = integers}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 0)
}
