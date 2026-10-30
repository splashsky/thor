package semantic

import "core:mem"
import "core:testing"

@(test)
distinct_boolean_typed_comparison_folds :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	boolean := operator_bool(t, artifact)
	flag, _ := artifact_distinct(artifact, boolean)
	ops := [?]Binary_Op{.Eq, .Ne}
	values := [?]string{"false", "true"}
	for op in ops {
		for first_value in values {
			for second_value in values {
				first, _ := artifact_constant_boolean(artifact, flag, first_value)
				second, _ := artifact_constant_boolean(artifact, flag, second_value)
				expected := "false"
				if (op == .Eq && first_value == second_value) || (op == .Ne && first_value != second_value) {expected = "true"}
				diagnostics: operator_case
				result, found, err := check_binary(artifact, op, {type = flag, constant = first}, {type = flag, constant = second}, boolean, {}, "x", "y", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
				testing.expect_value(t, err, Error.None)
				testing.expect_value(t, found, 0)
				testing.expect_value(t, result.type, boolean)
				testing.expect(t, result.boolean_result)
				text, text_error := constant_text(artifact, result.constant)
				testing.expect_value(t, text_error, Error.None)
				testing.expect_value(t, text, expected)
			}
		}
	}
}
