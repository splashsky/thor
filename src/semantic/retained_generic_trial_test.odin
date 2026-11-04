package semantic

import "../diagnostic"
import "../target"
import "core:testing"

// Reference: m3generics_group_exact_trial and its wrapped form.
@(test)
retained_generic_group_trials_are_isolated_and_recheck_the_winner :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "g(x)", .Identifier) {
		retained_builtin_test_destroy(&f)
		return
	}

	// Reference: m3generics_group_cross_family and its wrapped form.
	@(test)
	retained_generic_group_trials_rank_cross_family_conversion :: proc(t: ^testing.T) {
		f: Retained_Builtin_Test
		text := "g(1)"
		if !retained_builtin_test_make(t, &f, text, .Integer) {
			retained_builtin_test_destroy(&f)
			return
		}
		defer retained_builtin_test_destroy(&f)
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		file, _ := artifact_scope(f.artifact, f.scope, .File)
		if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
		i32_type, _ := retained_typed_basic(f.artifact, .I32)
		f32_type, _ := retained_typed_basic(f.artifact, .F32)
		data := (^Retained_Checker_Data)(f.checker)
		group, group_error := retained_universe_add(data, "g", .Procedure_Group, {mode = .Procedure_Group})
		if !testing.expect_value(t, group_error, Error.None) {return}
		for candidate in ([?]struct {name: string, type: Type_ID}{
			{"a", f32_type}, {"b", i32_type},
		}) {
			params, _ := artifact_scope(f.artifact, file, .Block)
			results, _ := artifact_scope(f.artifact, file, .Block)
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", candidate.type, {}), Error.None)
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", candidate.type, {}), Error.None)
			procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
			symbol, _ := artifact_symbol(f.artifact, candidate.name, file, .Procedure, procedure, false, {})
			testing.expect_value(t, retained_register_resolved_entity(f.checker, symbol, .Value), Error.None)
			testing.expect_value(t, artifact_proc_group_member(f.artifact, group, symbol), Error.None)
		}
		input := retained_builtin_test_input(&f)
		input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
		report: Uncovered_Report
		value_count := len(data.values)
		result, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.type, i32_type)
		testing.expect_value(t, len(data.values), value_count + 2)
	}

	// Reference: m3generics_group_untyped_trial and its wrapped form.
	@(test)
	retained_generic_group_trials_prefer_default_untyped_type :: proc(t: ^testing.T) {
		f: Retained_Builtin_Test
		text := "g(1)"
		if !retained_builtin_test_make(t, &f, text, .Integer) {
			retained_builtin_test_destroy(&f)
			return
		}
		defer retained_builtin_test_destroy(&f)
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		file, _ := artifact_scope(f.artifact, f.scope, .File)
		if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
		integer, _ := retained_typed_basic(f.artifact, .Int)
		i32_type, _ := retained_typed_basic(f.artifact, .I32)
		i64_type, _ := retained_typed_basic(f.artifact, .I64)
		data := (^Retained_Checker_Data)(f.checker)
		group, group_error := retained_universe_add(data, "g", .Procedure_Group, {mode = .Procedure_Group})
		if !testing.expect_value(t, group_error, Error.None) {return}
		for candidate in ([?]struct {name: string, parameter, result: Type_ID}{
			{"a", i32_type, i64_type},
			{"b", integer, i32_type},
		}) {
			params, _ := artifact_scope(f.artifact, file, .Block)
			results, _ := artifact_scope(f.artifact, file, .Block)
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", candidate.parameter, {}), Error.None)
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", candidate.result, {}), Error.None)
			procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
			symbol, _ := artifact_symbol(f.artifact, candidate.name, file, .Procedure, procedure, false, {})
			testing.expect_value(t, retained_register_resolved_entity(f.checker, symbol, .Value), Error.None)
			testing.expect_value(t, artifact_proc_group_member(f.artifact, group, symbol), Error.None)
		}
		input := retained_builtin_test_input(&f)
		input.number_reader = {user_data = &text, decode = retained_conditional_test_number}
		report: Uncovered_Report
		value_count := len(data.values)
		result, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.type, i32_type)
		testing.expect_value(t, len(data.values), value_count + 2)
	}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	file, _ := artifact_scope(f.artifact, f.scope, .File)
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
	integer, _ := retained_typed_basic(f.artifact, .Int)
	i32_type, _ := retained_typed_basic(f.artifact, .I32)
	i64_type, _ := retained_typed_basic(f.artifact, .I64)
	data := (^Retained_Checker_Data)(f.checker)
	group, group_error := retained_universe_add(data, "g", .Procedure_Group, {mode = .Procedure_Group})
	if !testing.expect_value(t, group_error, Error.None) {return}
	for candidate in ([?]struct {name: string, parameter, result: Type_ID}{
		{"a", i32_type, i64_type},
		{"b", integer, i32_type},
	}) {
		params, _ := artifact_scope(f.artifact, file, .Block)
		results, _ := artifact_scope(f.artifact, file, .Block)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", candidate.parameter, {}), Error.None)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", candidate.result, {}), Error.None)
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		symbol, _ := artifact_symbol(f.artifact, candidate.name, file, .Procedure, procedure, false, {})
		testing.expect_value(t, retained_register_resolved_entity(f.checker, symbol, .Value), Error.None)
		testing.expect_value(t, artifact_proc_group_member(f.artifact, group, symbol), Error.None)
	}
	_, argument_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
	if !testing.expect_value(t, argument_error, Error.None) {return}
	artifact, _ := artifact_data(f.artifact)
	type_count, value_count := len(artifact.types), len(data.values)
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := retained_builtin_test_input(&f)
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	testing.expect_value(t, result.type, i32_type)
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, len(artifact.types), type_count)
	testing.expect_value(t, len(data.values), value_count)
}
