package semantic

import "../target"
import "core:testing"

@(test)
retained_tuple_order_identity_extent_and_fork :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	alias, _ := artifact_alias(artifact, u8_type)
	elements := [?]Tuple_Element{{u8_type, "first"}, {u32_type, ""}}
	tuple, error := artifact_tuple(artifact, elements[:])
	if !testing.expect_value(t, error, Error.None) {return}
	elements[0] = {u32_type, "changed"}
	count, count_error := tuple_count(artifact, tuple)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 2)
	first, first_error := tuple_element(artifact, tuple, 0)
	second, second_error := tuple_element(artifact, tuple, 1)
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	testing.expect_value(t, first, u8_type)
	testing.expect_value(t, second, u32_type)
	name: [5]u8
	name_length, name_error := tuple_element_name(artifact, tuple, 0, name[:2])
	testing.expect_value(t, name_error, Error.Too_Small)
	testing.expect_value(t, name_length, 5)
	name_length, name_error = tuple_element_name(artifact, tuple, 0, name[:])
	testing.expect_value(t, name_error, Error.None)
	testing.expect_value(t, string(name[:name_length]), "first")
	name_length, name_error = tuple_element_name(artifact, tuple, 1, nil)
	testing.expect_value(t, name_error, Error.None)
	testing.expect_value(t, name_length, 0)
	_, error = tuple_element(artifact, tuple, -1)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = tuple_element(artifact, tuple, 2)
	testing.expect_value(t, error, Error.Invalid_Value)
	_, error = tuple_count(artifact, u8_type)
	testing.expect_value(t, error, Error.Invalid_Kind)
	_, error = artifact_tuple(artifact, []Tuple_Element{{0, ""}})
	testing.expect_value(t, error, Error.Invalid_Type)
	same, _ := artifact_tuple(artifact, []Tuple_Element{{alias, "different"}, {u32_type, "second"}})
	reordered, _ := artifact_tuple(artifact, []Tuple_Element{{u32_type, ""}, {u8_type, ""}})
	shorter, _ := artifact_tuple(artifact, []Tuple_Element{{u8_type, ""}})
	empty, _ := artifact_tuple(artifact, nil)
	for example in ([?]struct {other: Type_ID, equal: bool}{
		{same, true}, {reordered, false}, {shorter, false}, {empty, false},
	}) {
		equal, equal_error := types_equal(artifact, tuple, example.other)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	size, alignment, extent_error := type_extent(artifact, tuple, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(4))
	size, alignment, extent_error = type_extent(artifact, empty, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(0))
	testing.expect_value(t, alignment, u64(1))
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	destroy_artifact(&artifact)
	first, first_error = tuple_element(fork, tuple, 0)
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, first, u8_type)
	name_length, name_error = tuple_element_name(fork, tuple, 0, name[:])
	testing.expect_value(t, name_error, Error.None)
	testing.expect_value(t, string(name[:name_length]), "first")
}

@(test)
retained_procedure_result_type_preserves_arity_and_names :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "left", results, .Variable, u8_type, false, {})
	_, _ = artifact_symbol(artifact, "right", results, .Variable, u32_type, false, {})
	procedure, error := retained_proc_type(artifact, params, results, "")
	if !testing.expect_value(t, error, Error.None) {return}
	result, result_error := procedure_result_type(artifact, procedure)
	if !testing.expect_value(t, result_error, Error.None) {return}
	count, count_error := tuple_count(artifact, result)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 2)
	first, _ := tuple_element(artifact, result, 0)
	second, _ := tuple_element(artifact, result, 1)
	testing.expect_value(t, first, u8_type)
	testing.expect_value(t, second, u32_type)
	name: [16]u8
	length, name_error := tuple_element_name(artifact, result, 1, name[:])
	testing.expect_value(t, name_error, Error.None)
	testing.expect_value(t, string(name[:length]), "right")
	single, single_error := retained_test_proc(artifact, u8_type, u32_type, "", 0)
	testing.expect_value(t, single_error, Error.None)
	result, result_error = procedure_result_type(artifact, single)
	testing.expect_value(t, result_error, Error.None)
	testing.expect_value(t, result, u32_type)
	empty, empty_error := retained_test_proc(artifact, u8_type, 0, "", 0)
	testing.expect_value(t, empty_error, Error.None)
	result, result_error = procedure_result_type(artifact, empty)
	testing.expect_value(t, result_error, Error.None)
	testing.expect_value(t, result, Type_ID(0))
	_, result_error = procedure_result_type(artifact, u8_type)
	testing.expect_value(t, result_error, Error.Invalid_Kind)
}
