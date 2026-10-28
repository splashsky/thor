package semantic

import "../source"
import "core:testing"

@(test)
immutable_assignment_checks_value_and_compound_divisor :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	boolean := operator_bool_const(t, artifact, 0, true)
	target := [?]Assign_Target{{name = "A[0]", type = integer, mutable = false, span = source.Span{1, 4, 8}}}
	value := [?]Declare_Value{{value = {constant = boolean}, spelling = "true", folded = "true", span = source.Span{1, 9, 13}}}
	diagnostics: declare_case
	found, err := check_assign(artifact, target[:], value[:], false, .None, {}, {}, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign to 'A[0]'")
	testing.expect_value(t, diagnostics.messages[1].message, "Cannot convert untyped value 'true' to 'int' from 'untyped bool'")
	zero := declare_value(t, artifact, "0")
	zero.span = source.Span{1, 9, 10}
	values := [?]Declare_Value{zero}
	found, err = check_assign(artifact, target[:], values[:], false, .Quo, {}, {}, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Division by zero not allowed")
	testing.expect_value(t, diagnostics.messages[0].primary, zero.span)
}
