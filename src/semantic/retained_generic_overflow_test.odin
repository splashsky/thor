package semantic

import "../literal"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_generic_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.span.end - token.span.start != 3 || len(output) < 3 {return {}, false, .Invalid_Value}
	output[0], output[1], output[2] = 3, 0, 0
	return {kind = .Integer, base = 10, digits = output[:3]}, true, .None
}

// Reference: m3generics_group_overflow_trial and its wrapped form.
@(test)
retained_generic_group_skips_out_of_range_candidate :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "g(300)", .Integer) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	file, _ := artifact_scope(f.artifact, f.scope, .File)
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
	u8_type, _ := retained_typed_basic(f.artifact, .U8)
	i32_type, _ := retained_typed_basic(f.artifact, .I32)
	data := (^Retained_Checker_Data)(f.checker)
	group, group_error := retained_universe_add(data, "g", .Procedure_Group, {mode = .Procedure_Group})
	if !testing.expect_value(t, group_error, Error.None) {return}
	for candidate in ([?]struct {name: string, type: Type_ID}{{"a", u8_type}, {"b", i32_type}}) {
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
	input.number_reader = {decode = retained_generic_test_number}
	report: Uncovered_Report
	result, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	testing.expect_value(t, result.type, i32_type)
}
