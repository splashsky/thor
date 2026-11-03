package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_conj.
@(test)
retained_builtin_conj_constants_and_runtime_types :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Exact_Kind, untyped: Retained_Untyped_Kind, count: int}{
		{.Complex, .Complex, 2}, {.Quaternion, .Quaternion, 4},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		_ = retained_initialize_universe(f.checker, universe, target.windows_amd64(), {})
		f.scope = universe
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_untyped_basic(f.artifact, example.untyped)
		value := exact_test_components(example.kind, {"1", "2", "-3", "4"})
		exact, _ := retained_store_exact(data, 0, value)
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Conj), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			testing.expect_value(t, result.type, type)
			output := data.values[int(result.exact) - 1].value
			testing.expect_value(t, output.kind, example.kind)
			expected := [?]string{"1", "-2", "3", "-4"}
			for i in 0..<example.count {testing.expect_value(t, output.components[i].text, expected[i])}
		}
		retained_builtin_test_destroy(&f)
	}
	for array in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		_ = retained_initialize_universe(f.checker, universe, target.windows_amd64(), {})
		f.scope = universe
		data := (^Retained_Checker_Data)(f.checker)
		base, _ := retained_typed_basic(f.artifact, .Complex128)
		if array {base, _ = artifact_array(f.artifact, base, 2)}
		type, _ := artifact_distinct(f.artifact, base)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Conj), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, type)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_conj_invalid.
@(test)
retained_builtin_conj_rejects_noncomplex_basic :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	_ = retained_initialize_universe(f.checker, universe, target.windows_amd64(), {})
	f.scope = universe
	data := (^Retained_Checker_Data)(f.checker)
	type, _ := retained_untyped_basic(f.artifact, .Integer)
	exact, _ := retained_store_exact(data, 0, exact_test_int("1"))
	_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Conj), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Expected a complex or quaternion, got 'untyped integer'")
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4})
		}
	}
}
