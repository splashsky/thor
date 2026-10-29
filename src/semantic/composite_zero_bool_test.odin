package semantic

import "core:testing"

@(test)
composite_numeric_zero_suggests_false :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	b32, _ := artifact_boolean(artifact, 32)
	flag, _ := artifact_distinct(artifact, boolean)
	integer := operator_int(t, artifact, true, 32)
	float_zero, _ := artifact_constant_rational(artifact, 0, "0/1")
	cases := [?]struct {goal: Type_ID, spelling, folded, goal_text: string, value: Operand, expected: string}{
		{boolean, "0", "0", "bool", {constant = operator_const(t, artifact, 0, "0")}, "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{b32, "0.0", "0", "b32", {constant = float_zero}, "Cannot convert '0.0' to 'b32' from 'untyped float', got 0 - Did you want 'false'?"},
		{flag, "0", "0", "Flag", {constant = operator_const(t, artifact, 0, "0")}, "Cannot convert '0' to 'Flag' from 'untyped integer', got 0 - Did you want 'false'?"},
		{boolean, "1", "1", "bool", {constant = operator_const(t, artifact, 0, "1")}, "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
		{boolean, "N", "0", "bool", {type = integer, constant = operator_const(t, artifact, integer, "0")}, "Cannot assign value 'N' of type 'i32' to 'bool' in a structure literal"},
	}
	for item in cases {
		diagnostics: aggregate_case
		found, err := check_composite_value(artifact, item.goal, item.value, {}, item.spelling, item.folded, item.goal_text, " in a structure literal", test_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, item.expected)}
	}
}

@(test)
any_zero_slot_keeps_raw_pointer_diagnostic :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	zero := operator_const(t, artifact, 0, "0")
	diagnostics: aggregate_case
	found, err := check_any_slot(artifact, 0, Operand{constant = zero}, {}, "0", "0", test_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '0' to 'rawptr' from 'untyped integer', got 0")}
}
