package semantic

import "core:mem"
import "core:testing"

@(test)
distinct_boolean_literal_comparison_folds :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	boolean := operator_bool(t, artifact)
	flag, _ := artifact_distinct(artifact, boolean)
	typed, _ := artifact_constant_boolean(artifact, flag, "true")
	literal, _ := artifact_constant_boolean(artifact, 0, "false")
	for reversed in 0..<2 {
		left, right := Operand{type = flag, constant = typed}, Operand{constant = literal}
		if reversed == 1 {left, right = right, left}
		diagnostics: operator_case
		result, found, err := check_binary(artifact, .Eq, left, right, boolean, {}, "x", "false", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 0)
		testing.expect_value(t, result.type, boolean)
		testing.expect(t, result.boolean_result)
		text, text_error := constant_text(artifact, result.constant)
		testing.expect_value(t, text_error, Error.None)
		testing.expect_value(t, text, "false")
	}
}
