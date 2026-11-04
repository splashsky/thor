package semantic

import "../target"
import "core:testing"

// Reference: m3generics_group_any_int and its wrapped form.
@(test)
retained_generic_group_selects_any_int_conversion :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "g(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	file, _ := artifact_scope(f.artifact, f.scope, .File)
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
	i32_type, _ := retained_typed_basic(f.artifact, .I32)
	u32_type, _ := retained_typed_basic(f.artifact, .U32)
	u64_type, _ := retained_typed_basic(f.artifact, .U64)
	data := (^Retained_Checker_Data)(f.checker)
	group, group_error := retained_universe_add(data, "g", .Procedure_Group, {mode = .Procedure_Group})
	if !testing.expect_value(t, group_error, Error.None) {return}
	for candidate in ([?]struct {name: string, type: Type_ID, any_int: bool}{
		{"a", i32_type, true}, {"b", u64_type, false},
	}) {
		params, _ := artifact_scope(f.artifact, file, .Block)
		results, _ := artifact_scope(f.artifact, file, .Block)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", candidate.type, {}, candidate.any_int), Error.None)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", candidate.type, {}), Error.None)
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		input := retained_builtin_test_input(&f)
		_, signature_error := retained_generic_group_signature(input, procedure)
		testing.expect_value(t, signature_error, Error.None)
		symbol, _ := artifact_symbol(f.artifact, candidate.name, file, .Procedure, procedure, false, {})
		testing.expect_value(t, retained_register_resolved_entity(f.checker, symbol, .Value), Error.None)
		testing.expect_value(t, artifact_proc_group_member(f.artifact, group, symbol), Error.None)
	}
	_, argument_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = u32_type})
	if !testing.expect_value(t, argument_error, Error.None) {return}
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	result, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	testing.expect_value(t, result.type, i32_type)
}
