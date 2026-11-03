package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

// Reference: m3builtin_clamp.
@(test)
retained_builtin_clamp_selects_original_or_bound :: proc(t: ^testing.T) {
	for example in ([?]struct {values: [3]string, selected: int}{
		{{"3", "0", "10"}, 0}, {{"3", "9", "1"}, 1},
		{{"20", "0", "10"}, 2}, {{"1", "1", "1"}, 0},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		types: [3]Type_ID
		exacts: [3]Exact_ID
		for name, i in ([?]string{"x", "y", "z"}) {
			kind := target.Basic_Kind.I8 if i == 0 else target.Basic_Kind.I16 if i == 1 else target.Basic_Kind.I32
			types[i], _ = retained_typed_basic(f.artifact, kind)
			exacts[i], _ = retained_store_exact(data, 0, exact_test_int(example.values[i]))
			_, add_error := retained_universe_add(data, name, .Constant, {mode = .Constant, type = types[i], exact = exacts[i]})
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Clamp), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			testing.expect_value(t, result.type, types[example.selected])
			testing.expect_value(t, result.exact, exacts[example.selected])
		}
		retained_builtin_test_destroy(&f)
	}
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_minmax_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	type, _ := retained_untyped_basic(f.artifact, .String)
	exacts: [3]Exact_ID
	values := [?]string{"b", "c", "a"}
	for name, i in ([?]string{"x", "y", "z"}) {
		exacts[i], _ = retained_store_exact(data, 0, exact_string(values[i]))
		_, add_error := retained_universe_add(data, name, .Constant, {mode = .Constant, type = type, exact = exacts[i]})
		if !testing.expect_value(t, add_error, Error.None) {return}
	}
	report: Uncovered_Report
	result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Clamp), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect_value(t, result.exact, exacts[1])
	}
}

// Reference: m3builtin_clamp and m3builtin_clamp_invalid.
@(test)
retained_builtin_clamp_checks_runtime_and_invalid_values :: proc(t: ^testing.T) {
	for invalid in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		base, _ := retained_typed_basic(f.artifact, .I32)
		type, _ := artifact_distinct(f.artifact, base)
		untyped, _ := retained_untyped_basic(f.artifact, .Integer)
		boolean, _ := retained_untyped_basic(f.artifact, .Bool)
		number, _ := retained_store_exact(data, 0, exact_test_int("1"))
		truth, _ := retained_store_exact(data, 0, exact_bool(true))
		for name in ([?]string{"x", "y", "z"}) {
			value := Retained_Operand{mode = .Constant, type = untyped, exact = number}
			kind := Symbol_Kind.Constant
			if name == "x" {value, kind = {mode = .Variable, type = type}, .Variable}
			if invalid && name == "y" {value = {mode = .Constant, type = boolean, exact = truth}}
			_, add_error := retained_universe_add(data, name, kind, value)
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Clamp), &report)
		if testing.expect_value(t, error, Error.None) {
			if invalid {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].message, "Expected an ordered numeric or string type to 'clamp', got 'untyped bool'")
					testing.expect_value(t, messages[0].primary, source.Span{1, 0, 8})
				}
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, type)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_clamp_arity.
@(test)
retained_builtin_clamp_arity_names_written_callee :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Clamp), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Too few arguments for 'L', expected 3, got 1")
		testing.expect_value(t, messages[0].primary, source.Span{1, 3, 3})
	}
}
