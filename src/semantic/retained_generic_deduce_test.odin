package semantic

import "../target"
import "core:testing"

// Reference: m3generics_deduce_default and its wrapped form.
@(test)
retained_generic_deduction_defaults_and_preserves_first_binding :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	variable, _ := artifact_poly(artifact, "T")
	other, _ := artifact_poly(artifact, "U")
	integer, _ := retained_untyped_basic(artifact, .Integer)
	float, _ := retained_untyped_basic(artifact, .Float)
	nil_type, _ := retained_untyped_basic(artifact, .Nil)
	variables := [?]Type_ID{variable, other}
	inferred: [2]Type_ID
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	matched, infer_error := retained_deduce_polymorphic_argument(fork, variable, integer, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, true)
	basic, basic_error := retained_basic_info(fork, inferred[0])
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
	original_binding := inferred[0]
	matched, infer_error = retained_deduce_polymorphic_argument(fork, variable, float, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, true)
	testing.expect_value(t, inferred[0], original_binding)
	_, nil_error := retained_deduce_polymorphic_argument(fork, other, nil_type, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, nil_error, Error.Uncovered_Construct)
	testing.expect_value(t, inferred[1], Type_ID(0))
	_, parent_error := type_info(artifact, original_binding)
	testing.expect_value(t, parent_error, Error.Invalid_Type)
}

// Reference: m3generics_deduce_nested and its wrapped form.
@(test)
retained_generic_deduction_matches_pointer_and_slice_shapes :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	variable, _ := artifact_poly(artifact, "T")
	integer, _ := retained_typed_basic(artifact, .I16)
	pattern_slice, _ := artifact_slice(artifact, variable)
	pattern, _ := artifact_pointer(artifact, pattern_slice)
	actual_slice, _ := artifact_slice(artifact, integer)
	actual, _ := artifact_multi_pointer(artifact, actual_slice)
	variables := [?]Type_ID{variable}
	inferred: [1]Type_ID
	matched, infer_error := retained_deduce_polymorphic_argument(artifact, pattern, actual, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, true)
	testing.expect_value(t, inferred[0], integer)
	inferred[0] = 0
	distinct_slice, _ := artifact_distinct(artifact, actual_slice)
	matched, infer_error = retained_deduce_polymorphic_argument(artifact, pattern_slice, distinct_slice, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, inferred[0], Type_ID(0))
}

// Reference: m3generics_deduce_map and m3generics_deduce_map_conflict.
@(test)
retained_generic_deduction_matches_maps_atomically :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	key, _ := artifact_poly(artifact, "K")
	value, _ := artifact_poly(artifact, "V")
	string_type, _ := retained_typed_basic(artifact, .String)
	integer, _ := retained_typed_basic(artifact, .Int)
	pattern, _ := artifact_map(artifact, key, value)
	repeated, _ := artifact_map(artifact, key, key)
	actual, _ := artifact_map(artifact, string_type, integer)
	variables := [?]Type_ID{key, value}
	inferred: [2]Type_ID
	matched, infer_error := retained_deduce_polymorphic_argument(artifact, repeated, actual, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, inferred[0], Type_ID(0))
	testing.expect_value(t, inferred[1], Type_ID(0))
	matched, infer_error = retained_deduce_polymorphic_argument(artifact, pattern, actual, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, true)
	testing.expect_value(t, inferred[0], string_type)
	testing.expect_value(t, inferred[1], integer)
}

// Reference: m3generics_deduce_array and m3generics_deduce_array_conflict.
@(test)
retained_generic_deduction_checks_fixed_array_lengths :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	variable, _ := artifact_poly(artifact, "T")
	integer, _ := retained_typed_basic(artifact, .I32)
	pattern, _ := artifact_array(artifact, variable, 2)
	actual, _ := artifact_array(artifact, integer, 2)
	mismatched, _ := artifact_array(artifact, integer, 3)
	variables := [?]Type_ID{variable}
	inferred: [1]Type_ID
	matched, infer_error := retained_deduce_polymorphic_argument(artifact, pattern, mismatched, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, inferred[0], Type_ID(0))
	matched, infer_error = retained_deduce_polymorphic_argument(artifact, pattern, actual, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, true)
	testing.expect_value(t, inferred[0], integer)
}

// Reference: m3generics_deduce_concrete_leaf and m3generics_deduce_concrete_leaf_conflict.
@(test)
retained_generic_deduction_checks_concrete_leaves_atomically :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	variable, _ := artifact_poly(artifact, "K")
	string_type, _ := retained_typed_basic(artifact, .String)
	integer, _ := retained_typed_basic(artifact, .Int)
	short_integer, _ := retained_typed_basic(artifact, .I32)
	pattern, _ := artifact_map(artifact, variable, integer)
	actual, _ := artifact_map(artifact, string_type, integer)
	mismatched, _ := artifact_map(artifact, string_type, short_integer)
	variables := [?]Type_ID{variable}
	inferred: [1]Type_ID
	matched, infer_error := retained_deduce_polymorphic_argument(artifact, pattern, mismatched, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, inferred[0], Type_ID(0))
	matched, infer_error = retained_deduce_polymorphic_argument(artifact, pattern, actual, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, true)
	testing.expect_value(t, inferred[0], string_type)
}

// Reference: m3generics_deduce_dynamic and m3generics_deduce_dynamic_conflict.
@(test)
retained_generic_deduction_matches_dynamic_array_elements :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	variable, _ := artifact_poly(artifact, "T")
	integer, _ := retained_typed_basic(artifact, .I32)
	pattern_slice, _ := artifact_slice(artifact, variable)
	pattern, _ := retained_dynamic_array(artifact, pattern_slice)
	actual_slice, _ := artifact_slice(artifact, integer)
	actual, _ := retained_dynamic_array(artifact, actual_slice)
	mismatched, _ := artifact_array(artifact, actual_slice, 2)
	variables := [?]Type_ID{variable}
	inferred: [1]Type_ID
	matched, infer_error := retained_deduce_polymorphic_argument(artifact, pattern, mismatched, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, inferred[0], Type_ID(0))
	matched, infer_error = retained_deduce_polymorphic_argument(artifact, pattern, actual, variables[:], inferred[:], context.allocator)
	testing.expect_value(t, infer_error, Error.None)
	testing.expect_value(t, matched, true)
	testing.expect_value(t, inferred[0], integer)
}
