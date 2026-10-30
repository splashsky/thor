package semantic

import "core:testing"

@(test)
signature_numeric_zero_suggests_false :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	b32, _ := artifact_boolean(artifact, 32)
	flag, _ := artifact_distinct(artifact, boolean)
	integer := operator_int(t, artifact, true, 0)
	float_zero, _ := artifact_constant_rational(artifact, 0, "0/1")
	cases := [?]struct {goal: Type_ID, goal_text, spelling, folded: string, value: Operand, expected: string}{
		{boolean, "bool", "0", "0", {constant = operator_const(t, artifact, 0, "0")}, "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{b32, "b32", "0.0", "0", {constant = float_zero}, "Cannot convert '0.0' to 'b32' from 'untyped float', got 0 - Did you want 'false'?"},
		{flag, "Flag", "N", "0", {constant = operator_const(t, artifact, 0, "0")}, "Cannot convert 'N' to 'Flag' from 'untyped integer', got 0 - Did you want 'false'?"},
		{boolean, "bool", "1", "1", {constant = operator_const(t, artifact, 0, "1")}, "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
		{boolean, "bool", "T", "0", {type = integer, constant = operator_const(t, artifact, integer, "0")}, "Cannot assign value 'T' of type 'int' to 'bool' in parameter value"},
	}
	for item in cases {
		bindings := [?]Signature_Binding{{name = "x", type = item.goal, type_spelling = item.goal_text, has_default = true, default = item.value, default_spelling = item.spelling, default_folded = item.folded}}
		types: [1]Type_ID
		diagnostics: sig_case
		found, err := check_signature(artifact, bindings[:], nil, sig_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, item.expected)}
	}
}
