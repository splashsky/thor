package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_simd_numeric_binary.
@(test)
retained_builtin_simd_numeric_binary_checks_domains :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{
		.Intrinsic_SIMD_Sub, .Intrinsic_SIMD_Mul, .Intrinsic_SIMD_Div,
		.Intrinsic_SIMD_Min, .Intrinsic_SIMD_Max,
		.Intrinsic_SIMD_Pairwise_Add, .Intrinsic_SIMD_Pairwise_Sub,
	}) {
		for example in ([?]struct {basic: target.Basic_Kind, count: u64}{
			{.I32, 4}, {.F32, 4}, {.Bool, 4}, {.F32, 1},
		}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			element, _ := retained_typed_basic(f.artifact, example.basic)
			vector, _ := retained_simd_type(f.artifact, element, example.count)
			for name in ([2]string{"x", "y"}) {
				_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = vector})
			}
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
			invalid := example.basic == .Bool ||
				(kind == .Intrinsic_SIMD_Div && example.basic == .I32) ||
				(example.count == 1 && (kind == .Intrinsic_SIMD_Pairwise_Add || kind == .Intrinsic_SIMD_Pairwise_Sub))
			if invalid {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			} else if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, vector)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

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
