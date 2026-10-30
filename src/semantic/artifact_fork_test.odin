package semantic

import "core:mem"
import "core:testing"

@(test)
artifact_fork_keeps_existing_values_and_isolates_mutation :: proc(t: ^testing.T) {
	original, _ := create_artifact(context.allocator)
	defer destroy_artifact(&original)
	root, _ := artifact_scope(original, 0, .Package)
	integer, _ := artifact_integer(original, true, 0)
	array, _ := artifact_array(original, integer, 1)
	symbol, _ := artifact_symbol(original, "item", root, .Variable, 0, false, {})
	one, _ := artifact_constant_integer(original, integer, "1")
	literal, _ := artifact_constant_array(original, array, []Array_Constant_Element{{0, one}})
	uniform, _ := artifact_constant_array_fill(original, array, one)
	fork, err := fork_artifact(original, context.allocator)
	testing.expect_value(t, err, Error.None)
	if fork == nil { return }
	defer destroy_artifact(&fork)
	testing.expect_value(t, artifact_assign_symbol_type(fork, symbol, integer), Error.None)
	found_type, _ := symbol_type(original, symbol)
	testing.expect_value(t, found_type, Type_ID(0))
	_, err = artifact_symbol(original, "original_only", root, .Variable, integer, false, {})
	testing.expect_value(t, err, Error.None)
	missing, _ := lookup_name(fork, root, "original_only")
	testing.expect_value(t, missing, Symbol_ID(0))
	_, err = artifact_symbol(fork, "fork_only", root, .Variable, integer, false, {})
	testing.expect_value(t, err, Error.None)
	missing, _ = lookup_name(original, root, "fork_only")
	testing.expect_value(t, missing, Symbol_ID(0))
	destroy_artifact(&original)
	found: Symbol_ID
	found, err = lookup_name(fork, root, "item")
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, symbol)
	element: Constant_ID
	present: bool
	element, present, err = array_constant_element(fork, literal, 0)
	testing.expect_value(t, err, Error.None)
	testing.expect(t, present, "fork keeps array elements after original destruction")
	testing.expect_value(t, element, one)
	element, present, err = array_constant_element(fork, uniform, 0)
	testing.expect_value(t, err, Error.None)
	testing.expect(t, present, "fork keeps uniform array elements after original destruction")
	testing.expect_value(t, element, one)
	testing.expect_value(t, publish_artifact(fork), Error.None)
}

@(test)
artifact_fork_validates_inputs_and_unseals_copy :: proc(t: ^testing.T) {
	_, err := fork_artifact(nil, context.allocator)
	testing.expect_value(t, err, Error.Invalid_Artifact)
	original, _ := create_artifact(context.allocator)
	defer destroy_artifact(&original)
	_, err = fork_artifact(original, mem.Allocator{})
	testing.expect_value(t, err, Error.Invalid_Allocator)
	testing.expect_value(t, publish_artifact(original), Error.None)
	fork: Artifact
	fork, err = fork_artifact(original, context.allocator)
	testing.expect_value(t, err, Error.None)
	if fork == nil { return }
	defer destroy_artifact(&fork)
	_, err = artifact_scope(fork, 0, .Package)
	testing.expect_value(t, err, Error.None)
	_, err = artifact_scope(original, 0, .Package)
	testing.expect_value(t, err, Error.Published)
	testing.expect_value(t, publish_artifact(fork), Error.None)
}
