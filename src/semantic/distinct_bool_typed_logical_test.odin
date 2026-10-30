package semantic

import "core:mem"
import "core:testing"

@(test)
distinct_boolean_typed_logical_folds_left_type :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	boolean := operator_bool(t, artifact)
	flag, _ := artifact_distinct(artifact, boolean)
	other, _ := artifact_distinct(artifact, boolean)
	ops := [?]Binary_Op{.And, .Or}
	values := [?]string{"false", "true"}
	for op in ops {
		for first_value in values {
			for second_value in values {
				first, _ := artifact_constant_boolean(artifact, flag, first_value)
				second, _ := artifact_constant_boolean(artifact, other, second_value)
				for reversed in 0..<2 {
					left, right := Operand{type = flag, constant = first}, Operand{type = other, constant = second}
					expected_type := flag
					if reversed == 1 {left, right = right, left; expected_type = other}
					expected_text := "false"
					if (op == .And && first_value == "true" && second_value == "true") || (op == .Or && (first_value == "true" || second_value == "true")) {expected_text = "true"}
					diagnostics: operator_case
					result, found, err := check_binary(artifact, op, left, right, boolean, {}, "x", "y", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
					testing.expect_value(t, err, Error.None)
					testing.expect_value(t, found, 0)
					testing.expect_value(t, result.type, expected_type)
					testing.expect(t, !result.boolean_result)
					text, text_error := constant_text(artifact, result.constant)
					testing.expect_value(t, text_error, Error.None)
					testing.expect_value(t, text, expected_text)
				}
			}
		}
	}
}
