package semantic

import "../target"
import "core:testing"

// Reference: m3runtime_sanitizer_call and its wrapped form.
@(test)
retained_calls_preserve_sanitizer_exclusion_facts :: proc(t: ^testing.T) {
	for example in ([?]struct {group, enabled: bool, exclusions: u8}{
		{false, false, 1}, {false, false, 2}, {false, false, 4},
		{true, false, 7}, {false, true, 1},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		defer retained_builtin_test_destroy(&f)
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
		integer, _ := retained_typed_basic(f.artifact, .Int)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		if !testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", integer, {}), Error.None) ||
		   !testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None) {return}
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		name := "member" if example.group else "f"
		callee, _ := artifact_symbol(f.artifact, name, f.scope, .Procedure, procedure, false, {})
		if !testing.expect_value(t, retained_register_resolved_entity(f.checker, callee, .Value), Error.None) {return}
		policy := Retained_Instrumentation_Policy.Enabled if example.enabled else Retained_Instrumentation_Policy.Default
		if !testing.expect_value(t, retained_record_instrumentation(f.checker, callee, policy, example.exclusions), Error.None) {return}
		data := (^Retained_Checker_Data)(f.checker)
		if example.group {
			group, group_error := retained_universe_add(data, "f", .Procedure_Group, {mode = .Procedure_Group})
			if !testing.expect_value(t, group_error, Error.None) ||
			   !testing.expect_value(t, artifact_proc_group_member(f.artifact, group, callee), Error.None) {return}
		}
		_, argument_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
		if !testing.expect_value(t, argument_error, Error.None) {return}
		owner, _ := artifact_symbol(f.artifact, "owner", f.scope, .Procedure, procedure, false, {})
		input := retained_builtin_test_input(&f)
		input.retention_owner = owner
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if example.enabled {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Value)
		testing.expect_value(t, value.type, integer)
		entries := data.procedure_instrumentation
		if !testing.expect_value(t, len(entries), 1) {return}
		testing.expect_value(t, entries[0].symbol, callee)
		testing.expect_value(t, entries[0].no_sanitize, example.exclusions)
		count, count_error := retention_dependency_count(f.artifact)
		if !testing.expect_value(t, count_error, Error.None) {return}
		found := false
		for i in 0..<count {
			dependency, dependency_error := retention_dependency_at(f.artifact, i)
			if !testing.expect_value(t, dependency_error, Error.None) {return}
			if dependency.owner == owner && dependency.symbol == callee && dependency.reason == .Reference {found = true}
		}
		testing.expect(t, found)
	}
}
