package semantic

import "../target"
import "core:testing"

// Reference: m3_type_assignment_relation.
@(test)
retained_type_assignment_relation_classifies_proven_conversions :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	raw, _ := retained_typed_basic(artifact, .Rawptr)
	named_raw, _ := artifact_distinct(artifact, raw)
	floating, _ := retained_typed_basic(artifact, .F32)
	complex, _ := retained_typed_basic(artifact, .Complex64)
	named, _ := artifact_distinct(artifact, integer)
	other_named, _ := artifact_distinct(artifact, integer)
	alias, _ := artifact_alias(artifact, named)
	pointer, _ := artifact_pointer(artifact, integer)
	multi, _ := artifact_multi_pointer(artifact, integer)
	procedure, _ := retained_assign_test_proc(artifact, integer, integer, "")
	other_proc, _ := retained_assign_test_proc(artifact, integer, integer, "odin")
	named_proc, _ := artifact_distinct(artifact, procedure)
	other_named_proc, _ := artifact_distinct(artifact, other_proc)
	members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, members, alias, {})
	_ = retained_union_add(artifact, members, boolean, {})
	union_type, _ := retained_union_type(artifact, members)
	raw_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, raw_members, raw, {})
	raw_union, _ := retained_union_type(artifact, raw_members)
	for example in ([?]struct {
		source, destination: Type_ID,
		kind: Retained_Type_Assignment_Kind,
		variant: Type_ID,
		variant_conversion: Retained_Type_Assignment_Kind,
	}{
		{named, alias, .Identity, 0, .Not_Assignable},
		{named, other_named, .Not_Assignable, 0, .Not_Assignable},
		{named, integer, .Not_Assignable, 0, .Not_Assignable},
		{named_proc, other_named_proc, .Procedure, 0, .Not_Assignable},
		{pointer, multi, .Cross_Pointer, 0, .Not_Assignable},
		{multi, pointer, .Cross_Pointer, 0, .Not_Assignable},
		{pointer, raw, .Pointer_To_Raw, 0, .Not_Assignable},
		{named_raw, raw, .Pointer_To_Raw, 0, .Not_Assignable},
		{raw, named_raw, .Not_Assignable, 0, .Not_Assignable},
		{floating, complex, .Numeric, 0, .Not_Assignable},
		{named, union_type, .Union, alias, .Identity},
		{boolean, union_type, .Union, boolean, .Identity},
		{other_named, union_type, .Not_Assignable, 0, .Not_Assignable},
		{pointer, raw_union, .Union, raw, .Pointer_To_Raw},
	}) {
		relation, error := retained_type_assignment_relation(artifact, example.source, example.destination)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, relation.kind, example.kind)
		testing.expect_value(t, relation.variant, example.variant)
		testing.expect_value(t, relation.variant_conversion, example.variant_conversion)
	}
}

@(test)
retained_type_assignment_relation_fails_closed_for_unmodeled_variants :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	raw, _ := retained_typed_basic(artifact, .Rawptr)
	pointer, _ := artifact_pointer(artifact, integer)
	procedure, _ := retained_assign_test_proc(artifact, integer, integer, "")
	first, _ := artifact_distinct(artifact, integer)
	second, _ := artifact_distinct(artifact, integer)
	first_proc, _ := artifact_distinct(artifact, procedure)
	second_proc, _ := artifact_distinct(artifact, procedure)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, members, first, {})
	_ = retained_union_add(artifact, members, second, {})
	union_type, _ := retained_union_type(artifact, members)
	relation, exact_error := retained_type_assignment_relation(artifact, first, union_type)
	testing.expect_value(t, exact_error, Error.None)
	testing.expect_value(t, relation.kind, Retained_Type_Assignment_Kind.Union)
	testing.expect_value(t, relation.variant, first)
	relation, exact_error = retained_type_assignment_relation(artifact, second, union_type)
	testing.expect_value(t, exact_error, Error.None)
	testing.expect_value(t, relation.kind, Retained_Type_Assignment_Kind.Union)
	testing.expect_value(t, relation.variant, second)
	proc_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, proc_members, first_proc, {})
	testing.expect_value(t, retained_union_add(artifact, proc_members, second_proc, {}), Error.Invalid_Value)
	_ = retained_union_add(artifact, proc_members, boolean, {})
	proc_union, _ := retained_union_type(artifact, proc_members)
	proc_relation, proc_error := retained_type_assignment_relation(artifact, second_proc, proc_union)
	testing.expect_value(t, proc_error, Error.None)
	testing.expect_value(t, proc_relation.kind, Retained_Type_Assignment_Kind.Union)
	testing.expect_value(t, proc_relation.variant, first_proc)
	testing.expect_value(t, proc_relation.variant_conversion, Retained_Type_Assignment_Kind.Procedure)
	any, _ := retained_typed_basic(artifact, .Any)
	uncertain_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, uncertain_members, first_proc, {})
	_ = retained_union_add(artifact, uncertain_members, any, {})
	uncertain_union, _ := retained_union_type(artifact, uncertain_members)
	assignable, assign_error := retained_type_assignable(artifact, second_proc, uncertain_union)
	testing.expect_value(t, assign_error, Error.None)
	testing.expect(t, assignable)
	_, unselected_error := retained_type_assignment_relation(artifact, second_proc, uncertain_union)
	testing.expect_value(t, unselected_error, Error.Uncovered_Construct)
	manual_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "_", manual_members, .Variable, first_proc, false, {})
	_, _ = artifact_symbol(artifact, "_", manual_members, .Variable, second_proc, false, {})
	_, duplicate_error := retained_union_type(artifact, manual_members)
	testing.expect_value(t, duplicate_error, Error.Invalid_Value)
	inner_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, inner_members, raw, {})
	inner, _ := retained_union_type(artifact, inner_members)
	outer_members, _ := artifact_scope(artifact, 0, .Block)
	_ = retained_union_add(artifact, outer_members, inner, {})
	outer, _ := retained_union_type(artifact, outer_members)
	nested_assignable, nested_assign_error := retained_type_assignable(artifact, pointer, outer)
	testing.expect_value(t, nested_assign_error, Error.None)
	testing.expect(t, nested_assignable)
	_, nested_error := retained_type_assignment_relation(artifact, pointer, outer)
	testing.expect_value(t, nested_error, Error.Uncovered_Construct)
	unresolved, _ := artifact_reserve_named(artifact)
	_, unresolved_error := retained_type_assignment_relation(artifact, unresolved, integer)
	testing.expect_value(t, unresolved_error, Error.Uncovered_Construct)
	_, invalid_error := retained_type_assignment_relation(artifact, 0, integer)
	testing.expect_value(t, invalid_error, Error.Invalid_Type)
}

// Reference: m3_type_proc_pointer_subtype and m3_type_proc_pointer_subtype_nonzero.
@(test)
retained_procedure_assignment_proves_only_zero_offset_subtypes :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	base_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "value", base_scope, .Variable, integer, false, {})
	base, _ := retained_struct_type(artifact, base_scope)
	named_base, _ := artifact_distinct(artifact, base)
	base_pointer, _ := artifact_pointer(artifact, named_base)
	zero_scope, _ := artifact_scope(artifact, 0, .Block)
	zero_field, _ := artifact_symbol(artifact, "base", zero_scope, .Variable, named_base, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, zero_scope, zero_field, {}), Error.None)
	_, _ = artifact_symbol(artifact, "tail", zero_scope, .Variable, integer, false, {})
	zero, _ := retained_struct_type(artifact, zero_scope)
	zero_pointer, _ := artifact_pointer(artifact, zero)
	later_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "padding", later_scope, .Variable, integer, false, {})
	later_field, _ := artifact_symbol(artifact, "base", later_scope, .Variable, named_base, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, later_scope, later_field, {}), Error.None)
	later, _ := retained_struct_type(artifact, later_scope)
	later_pointer, _ := artifact_pointer(artifact, later)
	base_proc, _ := retained_assign_test_proc(artifact, base_pointer, 0, "")
	zero_proc, _ := retained_assign_test_proc(artifact, zero_pointer, 0, "")
	later_proc, _ := retained_assign_test_proc(artifact, later_pointer, 0, "")
	named_base_proc, _ := artifact_distinct(artifact, base_proc)
	named_zero_proc, _ := artifact_distinct(artifact, zero_proc)
	for example in ([?]struct {source, destination: Type_ID, kind: Retained_Type_Assignment_Kind}{
		{base_proc, base_proc, .Identity},
		{zero_proc, base_proc, .Procedure},
		{named_zero_proc, named_base_proc, .Procedure},
		{later_proc, base_proc, .Not_Assignable},
		{base_proc, zero_proc, .Not_Assignable},
	}) {
		relation, error := retained_procedure_assignment_on_target(artifact, example.source, example.destination, target.windows_amd64())
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, relation.kind, example.kind)
	}
	_, without_layout := retained_type_assignment_relation(artifact, zero_proc, base_proc)
	testing.expect_value(t, without_layout, Error.Uncovered_Construct)
}

@(test)
retained_procedure_assignment_fails_closed_for_using_pointer :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	base_scope, _ := artifact_scope(artifact, 0, .Block)
	base, _ := retained_struct_type(artifact, base_scope)
	named_base, _ := artifact_distinct(artifact, base)
	base_pointer, _ := artifact_pointer(artifact, named_base)
	fields, _ := artifact_scope(artifact, 0, .Block)
	pointer, _ := artifact_symbol(artifact, "pointer", fields, .Variable, base_pointer, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, fields, pointer, {}), Error.None)
	embedded, _ := artifact_symbol(artifact, "embedded", fields, .Variable, named_base, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, fields, embedded, {}), Error.None)
	record, _ := retained_struct_type(artifact, fields, raw_union = true)
	record_pointer, _ := artifact_pointer(artifact, record)
	source, _ := retained_assign_test_proc(artifact, record_pointer, 0, "")
	destination, _ := retained_assign_test_proc(artifact, base_pointer, 0, "")
	_, error := retained_procedure_assignment_on_target(artifact, source, destination, target.windows_amd64())
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
