package semantic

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
	_, nested_error := retained_type_assignment_relation(artifact, pointer, outer)
	testing.expect_value(t, nested_error, Error.Uncovered_Construct)
	unresolved, _ := artifact_reserve_named(artifact)
	_, unresolved_error := retained_type_assignment_relation(artifact, unresolved, integer)
	testing.expect_value(t, unresolved_error, Error.Uncovered_Construct)
	_, invalid_error := retained_type_assignment_relation(artifact, 0, integer)
	testing.expect_value(t, invalid_error, Error.Invalid_Type)
}
