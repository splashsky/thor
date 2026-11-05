package semantic

import "../target"
import "core:testing"

// Reference: m3builtin_fixed_point_wide and m3builtin_fixed_point_wide_wrapped.
@(test)
retained_builtin_fixed_point_retains_wide_helpers :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: target.Basic_Kind, named, wide, unsigned: bool}{
		{.I32, false, false, false}, {.U32, false, false, true},
		{.I64, true, true, false}, {.U64, true, true, true},
		{.I128, false, true, false}, {.U128, false, true, true},
		{.Int, false, true, false}, {.Uint, false, true, true},
		{.I64be, false, true, false}, {.U64be, false, true, true},
	}) {
		for kind in ([?]Builtin_Kind{.Intrinsic_Fixed_Point_Mul, .Intrinsic_Fixed_Point_Div, .Intrinsic_Fixed_Point_Mul_Sat, .Intrinsic_Fixed_Point_Div_Sat}) {
			f: Retained_Builtin_Test
			if !retained_builtin_simd_test_make(t, &f, 2, true) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			type, _ := retained_typed_basic(f.artifact, example.kind)
			if example.named {type, _ = artifact_distinct(f.artifact, type)}
			for name in ([2]string{"x", "y"}) {
				_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
			}
			untyped, _ := retained_untyped_basic(f.artifact, .Integer)
			exact, _ := retained_store_exact(data, 0, exact_test_int("1"))
			_, _ = retained_universe_add(data, "z", .Constant, {mode = .Constant, type = untyped, exact = exact})
			runtime, _ := artifact_scope(f.artifact, 0, .Package)
			params, _ := artifact_scope(f.artifact, 0, .Block)
			results, _ := artifact_scope(f.artifact, 0, .Block)
			proc_type, _ := retained_proc_type(f.artifact, params, results, "contextless")
			names := [2]string{"modti3", "divti3"}
			if example.unsigned {names = {"umodti3", "udivti3"}}
			helpers: [2]Symbol_ID
			for name, i in names {
				helpers[i], _ = artifact_symbol(f.artifact, name, runtime, .Procedure, proc_type, false, {})
			}
			owner, _ := artifact_symbol(f.artifact, "caller", f.scope, .Procedure, 0, false, {})
			input := retained_builtin_test_input(&f)
			input.runtime_scope, input.retention_owner = runtime, owner
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(input, Builtin_ID(kind), &report)
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				testing.expect_value(t, result.type, type)
				count, count_error := retention_dependency_count(f.artifact)
				testing.expect_value(t, count_error, Error.None)
				expected := 2 if example.wide else 0
				if testing.expect_value(t, count, expected) {
					for i in 0..<expected {
						dependency, dependency_error := retention_dependency_at(f.artifact, i)
						testing.expect_value(t, dependency_error, Error.None)
						testing.expect_value(t, dependency.owner, owner)
						testing.expect_value(t, dependency.symbol, helpers[i])
						testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Runtime_Support)
						testing.expect_value(t, dependency.span, result.provenance.span)
					}
				}
				_, repeat_error := check_retained_builtin(input, Builtin_ID(kind), &report)
				testing.expect_value(t, repeat_error, Error.None)
				count, count_error = retention_dependency_count(f.artifact)
				testing.expect_value(t, count_error, Error.None)
				testing.expect_value(t, count, expected)
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

@(test)
retained_builtin_fixed_point_wide_requires_helpers :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 2, true) {return}
	data := (^Retained_Checker_Data)(f.checker)
	type, _ := retained_typed_basic(f.artifact, .I64)
	for name in ([2]string{"x", "y"}) {
		_, _ = retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
	}
	untyped, _ := retained_untyped_basic(f.artifact, .Integer)
	exact, _ := retained_store_exact(data, 0, exact_test_int("1"))
	_, _ = retained_universe_add(data, "z", .Constant, {mode = .Constant, type = untyped, exact = exact})
	input := retained_builtin_test_input(&f)
	input.retention_owner, _ = artifact_symbol(f.artifact, "caller", f.scope, .Procedure, 0, false, {})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, missing := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul), &report)
	testing.expect_value(t, missing, Error.Uncovered_Construct)
	count, count_error := retention_dependency_count(f.artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 0)
	runtime, _ := artifact_scope(f.artifact, 0, .Package)
	params, _ := artifact_scope(f.artifact, 0, .Block)
	results, _ := artifact_scope(f.artifact, 0, .Block)
	proc_type, _ := retained_proc_type(f.artifact, params, results, "contextless")
	first, _ := artifact_symbol(f.artifact, "modti3", runtime, .Procedure, proc_type, false, {})
	input.runtime_scope = runtime
	report = {builtins = entries[:]}
	_, missing_second := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul), &report)
	testing.expect_value(t, missing_second, Error.Uncovered_Construct)
	count, count_error = retention_dependency_count(f.artifact)
	testing.expect_value(t, count_error, Error.None)
	if testing.expect_value(t, count, 1) {
		dependency, dependency_error := retention_dependency_at(f.artifact, 0)
		testing.expect_value(t, dependency_error, Error.None)
		testing.expect_value(t, dependency.symbol, first)
	}
	second, _ := artifact_symbol(f.artifact, "divti3", runtime, .Procedure, proc_type, false, {})
	_, complete := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Fixed_Point_Mul), &report)
	testing.expect_value(t, complete, Error.None)
	count, count_error = retention_dependency_count(f.artifact)
	testing.expect_value(t, count_error, Error.None)
	if testing.expect_value(t, count, 2) {
		dependency, dependency_error := retention_dependency_at(f.artifact, 1)
		testing.expect_value(t, dependency_error, Error.None)
		testing.expect_value(t, dependency.symbol, second)
	}
}
