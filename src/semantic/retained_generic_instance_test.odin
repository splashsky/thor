package semantic

import "core:mem"
import "core:testing"

// Reference: m3generics_record_instance_identity.
@(test)
retained_generic_instance_identity :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "Box", scope, .Constant, 0, false, {})
	other_owner, _ := artifact_symbol(artifact, "Other", scope, .Constant, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	integer_again, _ := artifact_integer(artifact, true, 32)
	alias, _ := artifact_alias(artifact, integer_again)
	distinct_type, _ := artifact_distinct(artifact, integer)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	buffer: [32]u8
	two_value, _ := exact_rune(2, buffer[:])
	two, _ := retained_store_exact(data, 0, two_value)
	two_again, _ := retained_store_exact(data, 0, two_value)
	three_value, _ := exact_rune(3, buffer[:])
	three, _ := retained_store_exact(data, 0, three_value)
	args := [?]Retained_Operand{
		{mode = .Type, type = integer},
		{mode = .Constant, type = integer, exact = two},
	}
	instance, created, error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect(t, created)
	state, state_error := retained_generic_instance_state(artifact, instance)
	testing.expect_value(t, state_error, Error.None)
	testing.expect_value(t, state, Retained_Generic_Instance_State.Resolving)

	args[0].type = alias
	args[1].type = integer_again
	args[1].exact = two_again
	same, created_again, same_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, same_error, Error.None)
	testing.expect(t, !created_again)
	testing.expect_value(t, same, instance)
	args[1].exact = three
	different_value, _, value_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, value_error, Error.None)
	testing.expect(t, different_value != instance)
	args[1].exact = two
	args[0].type = distinct_type
	different_type, _, type_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, type_error, Error.None)
	testing.expect(t, different_type != instance)
	args[0].type = integer
	args[1].type = distinct_type
	different_constant_type, _, constant_type_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, constant_type_error, Error.None)
	testing.expect(t, different_constant_type != instance)
	args[1].type = integer
	different_owner, _, owner_error := retained_generic_instance_reserve(checker, other_owner, args[:], context.allocator)
	testing.expect_value(t, owner_error, Error.None)
	testing.expect(t, different_owner != instance)
}

@(test)
retained_generic_instance_boolean_and_float_identity :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "Values", scope, .Constant, 0, false, {})
	boolean_type, _ := retained_typed_basic(artifact, .Bool)
	float_type, _ := retained_typed_basic(artifact, .F32)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	yes, _ := retained_store_exact(data, 0, exact_bool(true))
	no, _ := retained_store_exact(data, 0, exact_bool(false))
	one, _ := retained_store_exact(data, 0, Exact_Value{
		kind = .Float, components = {Exact_Scalar{kind = .Float, float = 1}, {}, {}, {}},
	})
	two, _ := retained_store_exact(data, 0, Exact_Value{
		kind = .Float, components = {Exact_Scalar{kind = .Float, float = 2}, {}, {}, {}},
	})
	args := [?]Retained_Operand{
		{mode = .Constant, type = boolean_type, exact = yes},
		{mode = .Constant, type = float_type, exact = one},
	}
	first, created, error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect(t, created)
	same, fresh, same_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, same_error, Error.None)
	testing.expect(t, !fresh && same == first)
	args[0].exact = no
	other_bool, _, bool_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, bool_error, Error.None)
	testing.expect(t, other_bool != first)
	args[0].exact, args[1].exact = yes, two
	other_float, _, float_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, float_error, Error.None)
	testing.expect(t, other_float != first && other_float != other_bool)
}

@(test)
retained_generic_instance_lifetime_and_retry :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "Box", scope, .Constant, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	text_type, _ := artifact_type(artifact, .String)
	checker, _ := create_retained_checker(artifact, context.allocator)
	data := (^Retained_Checker_Data)(checker)
	buffer: [32]u8
	value, _ := exact_rune(100, buffer[:])
	exact, _ := retained_store_exact(data, 0, value)
	text, _ := retained_store_exact(data, 0, exact_string("hello"))
	args := [?]Retained_Operand{
		{mode = .Constant, type = integer, exact = exact},
		{mode = .Constant, type = text_type, exact = text},
	}
	instance, created, error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	if !testing.expect_value(t, error, Error.None) {destroy_retained_checker(&checker); return}
	testing.expect(t, created)
	testing.expect_value(t, retained_generic_instance_suspend(artifact, instance), Error.None)
	state, _ := retained_generic_instance_state(artifact, instance)
	testing.expect_value(t, state, Retained_Generic_Instance_State.Incomplete)
	destroy_retained_checker(&checker)

	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	destroy_artifact(&artifact)
	fork_checker, _ := create_retained_checker(fork, context.allocator)
	defer destroy_retained_checker(&fork_checker)
	fork_data := (^Retained_Checker_Data)(fork_checker)
	value, _ = exact_rune(100, buffer[:])
	exact, _ = retained_store_exact(fork_data, 0, value)
	args[0].exact = exact
	text, _ = retained_store_exact(fork_data, 0, exact_string("hello"))
	args[1].exact = text
	reused, fresh, reuse_error := retained_generic_instance_reserve(fork_checker, owner, args[:], context.allocator)
	testing.expect_value(t, reuse_error, Error.None)
	testing.expect_value(t, reused, instance)
	testing.expect(t, !fresh)
	other_text, _ := retained_store_exact(fork_data, 0, exact_string("bye"))
	args[1].exact = other_text
	different, other_fresh, other_error := retained_generic_instance_reserve(fork_checker, owner, args[:], context.allocator)
	testing.expect_value(t, other_error, Error.None)
	testing.expect(t, other_fresh && different != instance)
	testing.expect_value(t, retained_generic_instance_resume(fork, instance), Error.None)
	members, _ := artifact_scope(fork, scope, .Block)
	pointer, _ := artifact_pointer(fork, instance)
	_, _ = artifact_symbol(fork, "next", members, .Variable, pointer, false, {})
	base, _ := artifact_struct(fork, members)
	testing.expect_value(t, retained_generic_instance_complete(fork, instance, base), Error.None)
	testing.expect_value(t, retained_generic_instance_complete(fork, different, base), Error.None)
	state, _ = retained_generic_instance_state(fork, instance)
	testing.expect_value(t, state, Retained_Generic_Instance_State.Complete)
	testing.expect_value(t, publish_artifact(fork), Error.None)
}

@(test)
retained_generic_instance_rejects_invalid_keys_and_transitions :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "Box", scope, .Constant, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	compound, _ := retained_store_exact(data, 0, Exact_Value{kind = .Compound})
	args := [?]Retained_Operand{{mode = .Constant, type = integer, exact = compound}}
	_, _, compound_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, compound_error, Error.Uncovered_Construct)
	args[0] = {mode = .Value, type = integer}
	_, _, mode_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, mode_error, Error.Invalid_Value)
	args[0] = {mode = .Type, type = integer}
	instance, _, error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect(t, publish_artifact(artifact) != .None)
	testing.expect_value(t, retained_generic_instance_complete(artifact, instance, integer), Error.Invalid_Kind)
	testing.expect_value(t, retained_generic_instance_resume(artifact, instance), Error.Invalid_Value)
	testing.expect_value(t, retained_generic_instance_suspend(artifact, instance), Error.None)
	testing.expect_value(t, retained_generic_instance_suspend(artifact, instance), Error.Invalid_Value)
	testing.expect_value(t, retained_generic_instance_resume(artifact, instance), Error.None)
}

@(test)
retained_generic_instance_allocation_failure_keeps_prefix :: proc(t: ^testing.T) {
	state := Return_Failure_Allocator{context.allocator, 10000}
	allocator := mem.Allocator{procedure = return_failure_allocator_proc, data = &state}
	artifact, artifact_error := create_artifact(allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "Box", scope, .Constant, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	artifact_data := (^Artifact_Data)(artifact)
	before := len(artifact_data.types)
	args := [?]Retained_Operand{{mode = .Type, type = integer}}
	state.remaining = 0
	_, _, error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, error, Error.Allocation_Failed)
	testing.expect_value(t, len(artifact_data.types), before)
	testing.expect_value(t, len(artifact_data.generic_instances), 0)
	state.remaining = 10000
	_, created, retry_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, retry_error, Error.None)
	testing.expect(t, created)
}

@(test)
retained_generic_procedure_instances_preserve_identity_and_lifetime :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "identity", scope, .Procedure, 0, false, {})
	other_owner, _ := artifact_symbol(artifact, "other", scope, .Procedure, 0, false, {})
	record_owner, _ := artifact_symbol(artifact, "Box", scope, .Constant, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	alias, _ := artifact_alias(artifact, integer)
	checker, _ := create_retained_checker(artifact, context.allocator)
	data := (^Retained_Checker_Data)(checker)
	buffer: [32]u8
	value, _ := exact_rune(2, buffer[:])
	exact, _ := retained_store_exact(data, 0, value)
	args := [?]Retained_Operand{
		{mode = .Type, type = integer},
		{mode = .Constant, type = integer, exact = exact},
	}
	record, _, record_error := retained_generic_instance_reserve(checker, record_owner, args[:], context.allocator)
	if !testing.expect_value(t, record_error, Error.None) {destroy_retained_checker(&checker); return}
	types_before := len((^Artifact_Data)(artifact).types)
	instance, created, error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	if !testing.expect_value(t, error, Error.None) {destroy_retained_checker(&checker); return}
	testing.expect(t, created)
	testing.expect_value(t, len((^Artifact_Data)(artifact).types), types_before)
	_, _, wrong_kind := retained_generic_procedure_state(artifact, Retained_Generic_Procedure_Instance_ID(1))
	testing.expect_value(t, wrong_kind, Error.Invalid_Kind)
	args[0].type = alias
	repeated, fresh, repeated_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, repeated_error, Error.None)
	testing.expect(t, !fresh && repeated == instance)
	other, _, other_error := retained_generic_procedure_reserve(checker, other_owner, args[:], context.allocator)
	testing.expect_value(t, other_error, Error.None)
	testing.expect(t, other != instance)
	value, _ = exact_rune(3, buffer[:])
	args[1].exact, _ = retained_store_exact(data, 0, value)
	different, _, value_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, value_error, Error.None)
	testing.expect(t, different != instance && different != other)
	testing.expect_value(t, retained_generic_procedure_suspend(artifact, instance), Error.None)
	destroy_retained_checker(&checker)

	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	destroy_artifact(&artifact)
	checker, _ = create_retained_checker(fork, context.allocator)
	defer destroy_retained_checker(&checker)
	value, _ = exact_rune(2, buffer[:])
	args[1].exact, _ = retained_store_exact((^Retained_Checker_Data)(checker), 0, value)
	reused, reused_fresh, reuse_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, reuse_error, Error.None)
	testing.expect(t, !reused_fresh && reused == instance)
	state, initial_signature, state_error := retained_generic_procedure_state(fork, instance)
	testing.expect_value(t, state_error, Error.None)
	testing.expect_value(t, state, Retained_Generic_Instance_State.Incomplete)
	testing.expect_value(t, initial_signature, Type_ID(0))
	testing.expect_value(t, retained_generic_procedure_resume(fork, instance), Error.None)
	params, _ := artifact_scope(fork, scope, .Block)
	results, _ := artifact_scope(fork, scope, .Block)
	signature, signature_error := retained_proc_type(fork, params, results, "")
	testing.expect_value(t, signature_error, Error.None)
	testing.expect_value(t, retained_generic_procedure_complete(fork, instance, signature), Error.None)
	completed_state, stored, completed_error := retained_generic_procedure_state(fork, instance)
	testing.expect_value(t, completed_error, Error.None)
	testing.expect_value(t, completed_state, Retained_Generic_Instance_State.Complete)
	testing.expect_value(t, stored, signature)
	_, record_state_error := retained_generic_instance_state(fork, signature)
	testing.expect_value(t, record_state_error, Error.Unresolved)
	record_state, retained_record_error := retained_generic_instance_state(fork, record)
	testing.expect_value(t, retained_record_error, Error.None)
	testing.expect_value(t, record_state, Retained_Generic_Instance_State.Resolving)
	testing.expect_value(t, retained_generic_procedure_complete(fork, instance, signature), Error.Invalid_Value)
	testing.expect(t, publish_artifact(fork) != .None)
}

// Reference: m3generics_procedure_value_identity.
@(test)
retained_generic_procedure_key_compares_nested_tuple_names :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "apply", scope, .Procedure, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	first_params, _ := artifact_scope(artifact, scope, .Block)
	first_results, _ := artifact_scope(artifact, scope, .Block)
	second_params, _ := artifact_scope(artifact, scope, .Block)
	second_results, _ := artifact_scope(artifact, scope, .Block)
	repeat_params, _ := artifact_scope(artifact, scope, .Block)
	repeat_results, _ := artifact_scope(artifact, scope, .Block)
	testing.expect_value(t, retained_proc_add(artifact, first_params, first_results, false, "first", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, second_params, second_results, false, "second", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, repeat_params, repeat_results, false, "first", integer, {}), Error.None)
	first, first_error := retained_proc_type(artifact, first_params, first_results, "")
	second, second_error := retained_proc_type(artifact, second_params, second_results, "")
	repeat, repeat_error := retained_proc_type(artifact, repeat_params, repeat_results, "")
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	testing.expect_value(t, repeat_error, Error.None)
	equal, equal_error := types_equal(artifact, first, second)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	first_slice, _ := artifact_slice(artifact, first)
	second_slice, _ := artifact_slice(artifact, second)
	repeat_slice, _ := artifact_slice(artifact, repeat)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	args := [?]Retained_Operand{{mode = .Type, type = first_slice}}
	instance, created, error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, created)
	args[0].type = second_slice
	other, other_created, other_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, other_error, Error.None)
	testing.expect(t, other_created && other != instance)
	args[0].type = repeat_slice
	repeated, fresh, repeated_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, repeated_error, Error.None)
	testing.expect(t, !fresh && repeated == instance)
	answer_params, _ := artifact_scope(artifact, scope, .Block)
	answer_results, _ := artifact_scope(artifact, scope, .Block)
	other_params, _ := artifact_scope(artifact, scope, .Block)
	other_results, _ := artifact_scope(artifact, scope, .Block)
	testing.expect_value(t, retained_proc_add(artifact, answer_params, answer_results, true, "answer", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, other_params, other_results, true, "other", integer, {}), Error.None)
	answer, answer_error := retained_proc_type(artifact, answer_params, answer_results, "")
	other_type, other_type_error := retained_proc_type(artifact, other_params, other_results, "")
	testing.expect_value(t, answer_error, Error.None)
	testing.expect_value(t, other_type_error, Error.None)
	args[0].type = answer
	answer_instance, _, answer_instance_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, answer_instance_error, Error.None)
	args[0].type = other_type
	other_instance, other_instance_created, other_instance_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, other_instance_error, Error.None)
	testing.expect(t, other_instance_created && other_instance != answer_instance)
}

@(test)
retained_generic_procedure_key_rejects_unproven_constant_tuple_values :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "apply", scope, .Procedure, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	first_params, _ := artifact_scope(artifact, scope, .Block)
	first_results, _ := artifact_scope(artifact, scope, .Block)
	second_params, _ := artifact_scope(artifact, scope, .Block)
	second_results, _ := artifact_scope(artifact, scope, .Block)
	_, _ = artifact_symbol(artifact, "N", first_params, .Constant, integer, false, {})
	_, _ = artifact_symbol(artifact, "N", second_params, .Constant, integer, false, {})
	first, _ := artifact_proc(artifact, first_params, first_results, "")
	second, _ := artifact_proc(artifact, second_params, second_results, "")
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	args := [?]Retained_Operand{{mode = .Type, type = first}}
	_, _, first_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, first_error, Error.Uncovered_Construct)
	args[0].type = second
	_, _, second_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, second_error, Error.Uncovered_Construct)
	_, same_error := retained_generic_unique_type_equal(artifact, first, first)
	testing.expect_value(t, same_error, Error.Uncovered_Construct)
	testing.expect_value(t, len((^Artifact_Data)(artifact).generic_instances), 0)
}

@(test)
retained_generic_procedure_key_normalizes_blank_tuple_names :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "apply", scope, .Procedure, 0, false, {})
	integer, _ := artifact_integer(artifact, true, 32)
	first, _ := artifact_tuple(artifact, []Tuple_Element{{type = integer, name = "_"}})
	second, _ := artifact_tuple(artifact, []Tuple_Element{{type = integer, name = ""}})
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	args := [?]Retained_Operand{{mode = .Type, type = first}}
	instance, _, error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, error, Error.None)
	args[0].type = second
	repeated, created, repeated_error := retained_generic_procedure_reserve(checker, owner, args[:], context.allocator)
	testing.expect_value(t, repeated_error, Error.None)
	testing.expect(t, !created && repeated == instance)
}
