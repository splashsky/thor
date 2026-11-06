package semantic

import "../target"
import "core:testing"

// Reference: m3runtime_cstring_to_string and its wrapped form.
@(test)
retained_runtime_cstring_cast_keeps_helper :: proc(t: ^testing.T) {
	for example in ([?]struct {from, to: target.Basic_Kind, helper: string, named: bool}{
		{.CString, .String, "cstring_to_string", false},
		{.CString16, .String16, "cstring16_to_string16", false},
		{.CString, .String, "cstring_to_string", true},
		{.CString16, .String16, "cstring16_to_string16", true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		defer retained_builtin_test_destroy(&f)
		from, _ := retained_typed_basic(f.artifact, example.from)
		to, _ := retained_typed_basic(f.artifact, example.to)
		if example.named {
			from, _ = artifact_distinct(f.artifact, from)
			to, _ = artifact_distinct(f.artifact, to)
		}

		runtime, _ := artifact_scope(f.artifact, 0, .Package)
		params, _ := artifact_scope(f.artifact, 0, .Block)
		results, _ := artifact_scope(f.artifact, 0, .Block)
		proc_type, _ := retained_proc_type(f.artifact, params, results, "contextless")
		helper, _ := artifact_symbol(f.artifact, example.helper, runtime, .Procedure, proc_type, false, {})
		owner, _ := artifact_symbol(f.artifact, "caller", f.scope, .Procedure, 0, false, {})
		input := retained_builtin_test_input(&f)
		input.runtime_scope, input.retention_owner = runtime, owner
		report: Uncovered_Report
		result, error := retained_cast_value(input, &report, {mode = .Variable, type = from}, to, false)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.type, to)
		count, count_error := retention_dependency_count(f.artifact)
		testing.expect_value(t, count_error, Error.None)
		if testing.expect_value(t, count, 1) {
			dependency, dependency_error := retention_dependency_at(f.artifact, 0)
			testing.expect_value(t, dependency_error, Error.None)
			testing.expect_value(t, dependency.owner, owner)
			testing.expect_value(t, dependency.symbol, helper)
			testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Runtime_Support)
		}
		root_count, root_error := retention_root_count(f.artifact)
		testing.expect_value(t, root_error, Error.None)
		testing.expect_value(t, root_count, 0)
	}
}

@(test)
retained_runtime_cstring_cast_requires_helper :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	from, _ := retained_typed_basic(f.artifact, .CString)
	to, _ := retained_typed_basic(f.artifact, .String)
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	_, error := retained_cast_value(input, &report, {mode = .Value, type = from}, to, false)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	count, count_error := retention_root_count(f.artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 0)
}
