package semantic

import "../target"
import "core:testing"

// Reference: m3fmt_group_set_field and m3fmt_group_matrix_field with wrapped forms.
@(test)
retained_group_checks_set_and_matrix_fields :: proc(t: ^testing.T) {
	for is_matrix in ([2]bool{false, true}) {
		for duplicate in ([2]bool{false, true}) {
			fixture: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &fixture, "f()", .Identifier) {
				retained_builtin_test_destroy(&fixture)
				return
			}
			defer retained_builtin_test_destroy(&fixture)
			integer, _ := retained_typed_basic(fixture.artifact, .Int)
			backing, _ := retained_typed_basic(fixture.artifact, .U8)
			element, _ := retained_typed_basic(fixture.artifact, .F32)
			field_type, type_error := retained_range_bit_set(
				fixture.artifact, integer, backing, 0, 7, target.windows_amd64(),
			)
			if is_matrix {field_type, type_error = retained_matrix_type(fixture.artifact, element, 2, 2, false)}
			if !testing.expect_value(t, type_error, Error.None) {return}
			fields, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
			_, field_error := artifact_symbol(fixture.artifact, "value", fields, .Variable, field_type, false, {})
			if !testing.expect_value(t, field_error, Error.None) {return}
			record, record_error := retained_struct_type(fixture.artifact, fields)
			if !testing.expect_value(t, record_error, Error.None) {return}
			pointer, pointer_error := artifact_pointer(fixture.artifact, record)
			if !testing.expect_value(t, pointer_error, Error.None) {return}
			owner, _ := artifact_symbol(fixture.artifact, "g", fixture.scope, .Constant, 0, false, {})
			members: [2]Symbol_ID
			for &member, index in members {
				params, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
				results, _ := artifact_scope(fixture.artifact, fixture.scope, .Block)
				if !testing.expect_value(t, retained_proc_add(fixture.artifact, params, results, false, "p", pointer, {}), Error.None) {return}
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
			unknown := input
			unknown.description = {}
			_, unknown_error := retained_generic_group_declare(unknown, members[:])
			testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
			group, error := retained_generic_group_declare(input, members[:])
			if duplicate {
				testing.expect_value(t, error, Error.Uncovered_Construct)
			} else if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, group.mode, Addressing_Mode.Procedure_Group)
				testing.expect_value(t, group.symbol, owner)
			}
		}
	}
}
