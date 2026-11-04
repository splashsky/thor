package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_abs_runtime_complex.
@(test)
retained_builtin_abs_runtime_complex_retains_helper :: proc(t: ^testing.T) {
	for example in ([?]struct {kind, result: target.Basic_Kind, helper: string, named: bool}{
		{.Complex64, .F32, "abs_complex64", true},
		{.Complex128, .F64, "abs_complex128", false},
		{.Quaternion128, .F32, "abs_quaternion128", false},
		{.Quaternion256, .F64, "abs_quaternion256", true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.kind)
		argument_type := type
		if example.named {type, _ = artifact_distinct(f.artifact, type)}
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		runtime, _ := artifact_scope(f.artifact, 0, .Package)
		params, _ := artifact_scope(f.artifact, 0, .Block)
		results, _ := artifact_scope(f.artifact, 0, .Block)
		_, _ = artifact_symbol(f.artifact, "x", params, .Variable, argument_type, false, {})
		result_type, _ := retained_typed_basic(f.artifact, example.result)
		_, _ = artifact_symbol(f.artifact, "", results, .Variable, result_type, false, {})
		proc_type, _ := retained_proc_type(f.artifact, params, results, "contextless")
		helper, _ := artifact_symbol(f.artifact, example.helper, runtime, .Procedure, proc_type, false, {})
		owner, _ := artifact_symbol(f.artifact, "caller", f.scope, .Procedure, 0, false, {})
		input := retained_builtin_test_input(&f)
		input.runtime_scope, input.retention_owner = runtime, owner
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Abs), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			basic, basic_error := retained_basic_info(f.artifact, result.type)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.typed, example.result)
			count, count_error := retention_dependency_count(f.artifact)
			testing.expect_value(t, count_error, Error.None)
			if testing.expect_value(t, count, 1) {
				dependency, dependency_error := retention_dependency_at(f.artifact, 0)
				testing.expect_value(t, dependency_error, Error.None)
				testing.expect_value(t, dependency.owner, owner)
				testing.expect_value(t, dependency.symbol, helper)
				testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Runtime_Support)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_abs_runtime_complex_requires_helper :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	type, _ := retained_typed_basic(f.artifact, .Complex64)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Abs), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
