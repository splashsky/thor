package semantic

import "core:testing"

// Reference: m3fmt_recursive_group, m3fmt_recursive_group_duplicate and their wrapped forms.
@(test)
retained_group_declaration_checks_indirect_recursive_signatures :: proc(t: ^testing.T) {
	for duplicate in ([2]bool{false, true}) {
		fixture: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &fixture, "f()", .Identifier) {
			retained_builtin_test_destroy(&fixture)
			return
		}
		defer retained_builtin_test_destroy(&fixture)
		integer, _ := retained_typed_basic(fixture.artifact, .Int)
		named, named_error := artifact_reserve_named(fixture.artifact)
		if !testing.expect_value(t, named_error, Error.None) {return}
		pointer, pointer_error := artifact_pointer(fixture.artifact, named)
		if !testing.expect_value(t, pointer_error, Error.None) {return}
		fields, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
		_, field_error := artifact_symbol(fixture.artifact, "next", fields, .Variable, pointer, false, {})
		if !testing.expect_value(t, field_error, Error.None) {return}
		record, record_error := retained_struct_type(fixture.artifact, fields)
		if !testing.expect_value(t, record_error, Error.None) {return}
		if !testing.expect_value(t, artifact_complete_named(fixture.artifact, named, record), Error.None) {return}
		owner, _ := artifact_symbol(fixture.artifact, "g", fixture.scope, .Constant, 0, false, {})
		members: [2]Symbol_ID
		for &member, index in members {
			params, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
			results, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
			if !testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, false, "n", pointer, {}), Error.None) {return}
			if index == 1 && !duplicate {
				if !testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, false, "x", integer, {}), Error.None) {return}
			}
			signature, signature_error := retained_proc_type(fixture.artifact, params, results, "")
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
		artifact := (^Artifact_Data)(fixture.artifact)
		path: [65]Type_ID
		_, known := retained_generic_self_cycle(input, artifact, named, 0, &path, 0)
		testing.expect(t, !known)
	}
}

@(test)
retained_group_recursive_proof_rejects_inline_cycles :: proc(t: ^testing.T) {
	fixture: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &fixture, "f()", .Identifier) {
		retained_builtin_test_destroy(&fixture)
		return
	}
	defer retained_builtin_test_destroy(&fixture)
	named, named_error := artifact_reserve_named(fixture.artifact)
	if !testing.expect_value(t, named_error, Error.None) {return}
	fields, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
	_, field_error := artifact_symbol(fixture.artifact, "bad", fields, .Variable, named, false, {})
	if !testing.expect_value(t, field_error, Error.None) {return}
	record, record_error := retained_struct_type(fixture.artifact, fields)
	if !testing.expect_value(t, record_error, Error.None) {return}
	if !testing.expect_value(t, artifact_complete_named(fixture.artifact, named, record), Error.None) {return}
	pointer, pointer_error := artifact_pointer(fixture.artifact, named)
	if !testing.expect_value(t, pointer_error, Error.None) {return}
	input := retained_builtin_test_input(&fixture)
	path: [65]Type_ID
	_, known := retained_generic_self_cycle(input, (^Artifact_Data)(fixture.artifact), pointer, 0, &path, 0, allow_proven_recursion = true)
	testing.expect(t, !known)
}
