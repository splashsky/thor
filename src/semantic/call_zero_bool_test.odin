package semantic

import "core:testing"

@(test)
call_numeric_zero_suggests_false :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	b32, _ := artifact_boolean(artifact, 32)
	flag, _ := artifact_distinct(artifact, boolean)
	integer := operator_int(t, artifact, true, 0)
	float_zero, _ := artifact_constant_rational(artifact, 0, "0/1")
	cases := [?]struct {goal: Type_ID, arg: Call_Argument, expected: string}{
		{boolean, call_int_arg(t, artifact, "0"), "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{b32, {name = "x", value = {constant = float_zero}, spelling = "0.0", folded = "0"}, "Cannot convert '0.0' to 'b32' from 'untyped float', got 0 - Did you want 'false'?"},
		{flag, call_int_arg(t, artifact, "0"), "Cannot convert '0' to 'the operand type' from 'untyped integer', got 0 - Did you want 'false'?"},
		{boolean, call_int_arg(t, artifact, "1"), "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
		{boolean, {value = {type = integer, constant = operator_const(t, artifact, integer, "0")}, spelling = "N", folded = "0"}, "Cannot assign value 'N' of type 'int' to 'bool' in a procedure argument"},
	}
	for item in cases {
		callee := call_proc(t, artifact, {"x"}, {item.goal}, {}, 0)
		args := [?]Call_Argument{item.arg}
		diagnostics: call_case
		_, found, err := check_call(artifact, callee, "f", args[:], {}, nil, call_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, item.expected)}
	}
}
