package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_len_cstrings.
@(test)
retained_builtin_cstring_len_retains_correct_runtime_helper :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, helper: string}{
		{.CString, "cstring_len"}, {.CString16, "cstring16_len"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		type, _ := retained_typed_basic(f.artifact, example.kind)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		runtime, _ := artifact_scope(f.artifact, 0, .Package)
		params, _ := artifact_scope(f.artifact, 0, .Block)
		results, _ := artifact_scope(f.artifact, 0, .Block)
		_, _ = artifact_symbol(f.artifact, "s", params, .Variable, type, false, {})
		result_type, _ := retained_typed_basic(f.artifact, .Int)
		_, _ = artifact_symbol(f.artifact, "", results, .Variable, result_type, false, {})
		proc_type, _ := retained_proc_type(f.artifact, params, results, "contextless")
		helper, _ := artifact_symbol(f.artifact, example.helper, runtime, .Procedure, proc_type, false, {})
		owner, _ := artifact_symbol(f.artifact, "caller", f.scope, .Procedure, 0, false, {})
		input.runtime_scope, input.retention_owner = runtime, owner
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			basic, basic_error := retained_basic_info(f.artifact, result.type)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
			count, count_error := retention_dependency_count(f.artifact)
			testing.expect_value(t, count_error, Error.None)
			if testing.expect_value(t, count, 1) {
				dependency, dependency_error := retention_dependency_at(f.artifact, 0)
				testing.expect_value(t, dependency_error, Error.None)
				testing.expect_value(t, dependency.owner, owner)
				testing.expect_value(t, dependency.symbol, helper)
				testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Runtime_Support)
			}
			input.expected_type, _ = retained_typed_basic(f.artifact, .Uint)
			hinted, hint_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
			if testing.expect_value(t, hint_error, Error.None) {
				testing.expect_value(t, hinted.type, input.expected_type)
			}
			count, _ = retention_dependency_count(f.artifact)
			testing.expect_value(t, count, 1)
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_cstring_len_requires_resolved_helper :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	input := retained_builtin_test_input(&f)
	type, _ := retained_typed_basic(f.artifact, .CString)
	data := (^Retained_Checker_Data)(f.checker)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
	input.retention_owner, _ = artifact_symbol(f.artifact, "caller", f.scope, .Procedure, 0, false, {})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, missing := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
	testing.expect_value(t, missing, Error.Uncovered_Construct)
	runtime, _ := artifact_scope(f.artifact, 0, .Package)
	_, _ = artifact_symbol(f.artifact, "cstring_len", runtime, .Constant, 0, false, {})
	input.runtime_scope = runtime
	_, unresolved := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
	testing.expect_value(t, unresolved, Error.Uncovered_Construct)
	runtime, _ = artifact_scope(f.artifact, 0, .Package)
	_, _ = artifact_symbol(f.artifact, "cstring_len", runtime, .Procedure, 0, false, {})
	input.runtime_scope = runtime
	_, untyped := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
	testing.expect_value(t, untyped, Error.Uncovered_Construct)
	runtime, _ = artifact_scope(f.artifact, 0, .Package)
	_, _ = artifact_symbol(f.artifact, "cstring_len", runtime, .Procedure, type, false, {})
	input.runtime_scope = runtime
	_, non_proc := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
	testing.expect_value(t, non_proc, Error.Uncovered_Construct)
	count, count_error := retention_dependency_count(f.artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 0)
}
