package semantic

import "../source"
import "core:mem"
import "core:testing"

@(test)
distinct_boolean_logical_scalar_mismatch_span :: proc(t: ^testing.T) {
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
	integer := operator_int(t, artifact, true, 0)
	span := source.Span{1, 12, 14}
	for reversed in 0..<2 {
		left, right := Operand{type = flag}, Operand{type = integer}
		left_text, right_text := "x", "y"
		expected := "Mismatched types in binary expression 'x && y' : 'Flag' vs 'int'"
		if reversed == 1 {
			left, right = right, left
			left_text, right_text = right_text, left_text
			expected = "Mismatched types in binary expression 'y && x' : 'int' vs 'Flag'"
		}
		diagnostics: operator_case
		_, found, err := check_binary(artifact, .And, left, right, boolean, span, left_text, right_text, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {
			testing.expect_value(t, diagnostics.messages[0].message, expected)
			testing.expect_value(t, diagnostics.messages[0].primary, source.Span{1, 12, 12})
		}
	}
}
