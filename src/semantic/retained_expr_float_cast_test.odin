package semantic

import "../target"
import "core:testing"

// Reference: m3numeric_float_cast and m3numeric_float_cast_wrapped.
@(test)
retained_runtime_float_casts_keep_helpers :: proc(t: ^testing.T) {
	for example in ([?]struct {from, to: target.Basic_Kind, helpers: []string, named: bool}{
		{.F16, .F32, {"gnu_h2f_ieee", "extendhfsf2"}, false},
		{.F32, .F16, {"truncsfhf2", "truncdfhf2", "gnu_f2h_ieee"}, true},
		{.F64, .F32, {}, false},
		{.F16, .F16, {}, true},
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
		helpers: [3]Symbol_ID
		for name, index in example.helpers {
			helpers[index], _ = artifact_symbol(f.artifact, name, runtime, .Procedure, proc_type, false, {})
		}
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
		if !testing.expect_value(t, count, len(example.helpers)) {continue}
		for helper, index in helpers[:count] {
			dependency, dependency_error := retention_dependency_at(f.artifact, index)
			testing.expect_value(t, dependency_error, Error.None)
			testing.expect_value(t, dependency.owner, owner)
			testing.expect_value(t, dependency.symbol, helper)
			testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Runtime_Support)
			root, root_error := retention_root_at(f.artifact, index)
			testing.expect_value(t, root_error, Error.None)
			testing.expect_value(t, root.symbol, helper)
			testing.expect_value(t, root.reason, Retention_Root_Reason.Required)
		}
		root_count, root_count_error := retention_root_count(f.artifact)
		testing.expect_value(t, root_count_error, Error.None)
		testing.expect_value(t, root_count, count)
	}
}

@(test)
retained_runtime_float_cast_requires_helpers :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
	defer retained_builtin_test_destroy(&f)
	from, _ := retained_typed_basic(f.artifact, .F16)
	to, _ := retained_typed_basic(f.artifact, .F32)
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	_, error := retained_cast_value(input, &report, {mode = .Value, type = from}, to, false)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	count, count_error := retention_root_count(f.artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 0)
}
