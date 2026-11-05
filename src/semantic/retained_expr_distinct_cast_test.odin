package semantic

import "../target"
import "core:testing"

// Reference: m3fmt_named_cast and its wrapped form.
@(test)
retained_untyped_cast_to_distinct_scalar :: proc(t: ^testing.T) {
	fixture: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &fixture, "f()", .Identifier) {
		retained_builtin_test_destroy(&fixture)
		return
	}
	defer retained_builtin_test_destroy(&fixture)
	data := (^Retained_Checker_Data)(fixture.checker)
	for example in ([?]struct {source: Retained_Untyped_Kind, target: target.Basic_Kind, value: Exact_Value}{
		{.Bool, .B32, exact_bool(true)},
		{.Integer, .I8, exact_test_int("-42")},
	}) {
		source, _ := retained_untyped_basic(fixture.artifact, example.source)
		basic, _ := retained_typed_basic(fixture.artifact, example.target)
		destination, _ := artifact_distinct(fixture.artifact, basic)
		exact, exact_error := retained_store_exact(data, 0, example.value)
		if !testing.expect_value(t, exact_error, Error.None) {return}
		input := retained_builtin_test_input(&fixture)
		report: Uncovered_Report
		result, error := retained_cast_value(input, &report, {mode = .Constant, type = source, exact = exact}, destination, false)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, result.type, destination)
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		if !testing.expect(t, result.exact != 0) {continue}
		stored := data.values[int(result.exact) - 1].value
		testing.expect_value(t, stored.kind, example.value.kind)
		if example.source == .Bool {testing.expect_value(t, stored.boolean, true)}
		if example.source == .Integer {testing.expect_value(t, stored.components[0].text, "-42")}
	}
}
