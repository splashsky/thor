package semantic

import "core:testing"

// Reference: m3fmt_optional_group, m3fmt_optional_group_duplicate and their wrapped forms.
@(test)
retained_group_declaration_accepts_optional_result_member :: proc(t: ^testing.T) {
	for duplicate in ([2]bool{false, true}) {
		fixture: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &fixture, "f()", .Identifier) {
			retained_builtin_test_destroy(&fixture)
			return
		}
		defer retained_builtin_test_destroy(&fixture)
		integer, _ := retained_typed_basic(fixture.artifact, .Int)
		boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
		string_type, _ := retained_typed_basic(fixture.artifact, .String)
		owner, owner_error := artifact_symbol(fixture.artifact, "g", fixture.scope, .Constant, 0, false, {})
		if !testing.expect_value(t, owner_error, Error.None) {return}
		members: [2]Symbol_ID
		for &member, index in members {
			params, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
			results, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
			parameter_type := integer if index == 0 || duplicate else string_type
			if !testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, false, "x", parameter_type, {}), Error.None) {return}
			if !testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, true, "", integer, {}), Error.None) {return}
			if index == 0 {
				if !testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, true, "", boolean, {}), Error.None) {return}
			}
			signature, signature_error := retained_proc_type(fixture.artifact, params, results, "", optional = .Boolean if index == 0 else .None)
			if !testing.expect_value(t, signature_error, Error.None) {return}
			member, _ = artifact_symbol(fixture.artifact, "a" if index == 0 else "b", fixture.scope, .Procedure, signature, false, {})
			if !testing.expect_value(t, retained_register_resolved_entity(fixture.checker, member, .Value), Error.None) {return}
		}
		input := retained_builtin_test_input(&fixture)
		input.retention_owner = owner
		group, error := retained_generic_group_declare(input, members[:])
		if duplicate {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, group.mode, Addressing_Mode.Procedure_Group)
		testing.expect_value(t, group.symbol, owner)
		data := (^Artifact_Data)(fixture.artifact)
		testing.expect_value(t, len(data.group_members), 2)
	}
}
