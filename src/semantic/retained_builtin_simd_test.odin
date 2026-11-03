package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3builtin_simd_add and m3builtin_simd_add_scalar.
@(test)
retained_builtin_simd_add_checks_operand_types :: proc(t: ^testing.T) {
	for example in ([?]struct {x_vector, y_vector: bool, primary: source.Span}{
		{true, true, {}},
		{false, false, {1, 2, 3}},
		{true, false, {1, 4, 5}},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .F32)
		vector, _ := retained_simd_type(f.artifact, element, 4)
		for item in ([?]struct {name: string, vector: bool}{{"x", example.x_vector}, {"y", example.y_vector}}) {
			type := vector if item.vector else element
			_, add_error := retained_universe_add(data, item.name, .Variable, {mode = .Variable, type = type})
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}

		// Reference: m3builtin_simd_add_tuple.
		@(test)
		retained_builtin_simd_add_defers_tuple_diagnostics :: proc(t: ^testing.T) {
			for tuple_first in ([2]bool{true, false}) {
				f: Retained_Builtin_Test
				if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
				data := (^Retained_Checker_Data)(f.checker)
				element, _ := retained_typed_basic(f.artifact, .F32)
				vector, _ := retained_simd_type(f.artifact, element, 4)
				tuple, _ := artifact_tuple(f.artifact, []Tuple_Element{{type = element}, {type = element}})
				x := tuple if tuple_first else vector
				y := vector if tuple_first else tuple
				_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = x})
				_, _ = retained_universe_add(data, "y", .Variable, {mode = .Value, type = y})
				entries: [1]Builtin_Uncovered
				report := Uncovered_Report{builtins = entries[:]}
				_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Add), &report)
				testing.expect_value(t, error, Error.Uncovered_Construct)
				retained_builtin_test_destroy(&f)
			}
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_SIMD_Add), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 6}})
			if example.x_vector && example.y_vector {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, vector)
				testing.expect_value(t, sink.message_count, 0)
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "'simd_add' expected a simd vector type")
					testing.expect_value(t, messages[0].primary, example.primary)
				}
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
