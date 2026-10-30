package semantic

import "core:mem"
import "core:testing"

@(test)
distinct_boolean_numeric_conversion_keeps_fold :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	boolean := operator_bool(t, artifact)
	flag, _ := artifact_distinct(artifact, boolean)
	root, _ := artifact_scope(artifact, 0, .Package)
	_, _ = artifact_symbol(artifact, "Flag", root, .Type_Name, flag, false, {})
	half, _ := artifact_constant_rational(artifact, 0, "1/2")
	cases := [?]struct {op: Binary_Op, value: Operand, spelling, message: string}{
		{.Eq, {constant = operator_const(t, artifact, 0, "0")}, "0", "Cannot convert '0' to 'Flag' from 'untyped integer', got 0 - Did you want 'false'?"},
		{.Add, {constant = operator_const(t, artifact, 0, "1")}, "1", "Cannot convert '1' to 'Flag' from 'untyped integer', got 1"},
		{.Lt, {constant = half}, "0.5", "Cannot convert '0.5' to 'Flag' from 'untyped float', got 1.0/2"},
	}
	for item in cases {
		diagnostics: operator_case
		_, found, err := check_binary(artifact, item.op, Operand{type = flag}, item.value, boolean, {}, "x", item.spelling, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, item.message)}
	}
}
