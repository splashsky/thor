package semantic

import "core:testing"
import "core:mem"

@(test)
binary_numeric_zero_suggests_false :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	boolean := operator_bool(t, artifact)
	zero := Operand{constant = operator_const(t, artifact, 0, "0")}
	float_zero, _ := artifact_constant_rational(artifact, 0, "0/1")
	ops := [?]Binary_Op{.Eq, .Add, .Bit_And, .And}
	for op in ops {
		for reversed in 0..<2 {
			left := Operand{type = boolean}
			right := zero
			left_text, right_text := "x", "0"
			if reversed == 1 {
				left, right = right, left
				left_text, right_text = right_text, left_text
			}
			diagnostics: operator_case
			_, found, err := check_binary(artifact, op, left, right, boolean, {}, left_text, right_text, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, found, 1)
			if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?")}
		}
	}
	float_ops := [?]Binary_Op{.Bit_And, .Eq}
	for op in float_ops {
		diagnostics: operator_case
		_, found, err := check_binary(artifact, op, Operand{type = boolean}, Operand{constant = float_zero}, boolean, {}, "x", "0.0", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '0.0' to 'bool' from 'untyped float', got 0 - Did you want 'false'?")}
	}
}
