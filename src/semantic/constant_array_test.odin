package semantic

import "../diagnostic"
import "../source"
import "core:testing"

@(test)
array_constants_own_elements_and_validate_references :: proc(t: ^testing.T) {
	artifact, err := create_artifact(context.allocator)
	testing.expect_value(t, err, Error.None)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	array, _ := artifact_array(artifact, integer, 3)
	one, _ := artifact_constant_integer(artifact, integer, "1")
	two, _ := artifact_constant_integer(artifact, integer, "2")
	wrong, _ := artifact_constant_boolean(artifact, boolean, "true")
	entries := [?]Array_Constant_Element{{0, one}, {2, two}}
	id, made_error := artifact_constant_array(artifact, array, entries[:])
	testing.expect_value(t, made_error, Error.None)
	entries[0].value = two
	value, found, get_error := array_constant_element(artifact, id, 0)
	testing.expect_value(t, get_error, Error.None)
	testing.expect(t, found, "explicit element found")
	testing.expect_value(t, value, one)
	_, missing, missing_error := array_constant_element(artifact, id, 1)
	testing.expect_value(t, missing_error, Error.None)
	testing.expect(t, !missing, "omitted element stays absent")
	_, _, bounds_error := array_constant_element(artifact, id, 3)
	testing.expect_value(t, bounds_error, Error.Invalid_Value)
	_, bad_type := artifact_constant_array(artifact, array, []Array_Constant_Element{{0, wrong}})
	testing.expect_value(t, bad_type, Error.Invalid_Type)
	_, bad_id := artifact_constant_array(artifact, array, []Array_Constant_Element{{0, 999}})
	testing.expect_value(t, bad_id, Error.Invalid_Constant)
	_, duplicate := artifact_constant_array(artifact, array, []Array_Constant_Element{{0, one}, {0, two}})
	testing.expect_value(t, duplicate, Error.Invalid_Value)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	_, published := artifact_constant_array(artifact, array, nil)
	testing.expect_value(t, published, Error.Published)
	value, found, get_error = array_constant_element(artifact, id, 2)
	testing.expect_value(t, get_error, Error.None)
	testing.expect(t, found, "published element found")
	testing.expect_value(t, value, two)
}

@(test)
array_constant_index_folds_and_reports_missing_elements :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	array, _ := artifact_array(artifact, integer, 3)
	one, _ := artifact_constant_integer(artifact, integer, "1")
	index_zero, _ := artifact_constant_integer(artifact, 0, "0")
	index_one, _ := artifact_constant_integer(artifact, 0, "1")
	constant, _ := artifact_constant_array(artifact, array, []Array_Constant_Element{{0, one}})
	messages: [4]diagnostic.Message
	labels: [4]diagnostic.Label
	text: [512]u8
	base_span := source.Span{1, 2, 3}
	answer, count, err := check_index(artifact, {type = array, constant = constant}, {constant = index_zero}, {}, {}, base_span, "0", "A", "", "", test_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 0)
	testing.expect_value(t, answer.constant, one)
	_, count, err = check_index(artifact, {type = array, constant = constant}, {constant = index_one}, {}, {}, base_span, "1", "A", "", "", test_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Cannot index a constant 'A' with index 1")
	testing.expect_value(t, messages[0].primary, base_span)
	_, count, err = check_index(artifact, {type = array, constant = constant}, {type = integer}, {}, {}, base_span, "i", "A", "", "", test_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Cannot index a constant 'A' with a variable index")
	index_three, _ := artifact_constant_integer(artifact, 0, "3")
	_, count, err = check_index(artifact, {type = array, constant = constant}, {constant = index_three}, {}, {}, base_span, "3", "A", "", "", test_description(), context.allocator, messages[:], labels[:], text[:], false)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Index '3' is out of bounds range 0..<3, got 3")
}

@(test)
nested_array_constants_validate_publication :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	inner_type, _ := artifact_array(artifact, integer, 1)
	outer_type, _ := artifact_array(artifact, inner_type, 1)
	one, _ := artifact_constant_integer(artifact, integer, "1")
	inner, _ := artifact_constant_array(artifact, inner_type, []Array_Constant_Element{{0, one}})
	outer, err := artifact_constant_array(artifact, outer_type, []Array_Constant_Element{{0, inner}})
	testing.expect_value(t, err, Error.None)
	found, ok, get_error := array_constant_element(artifact, outer, 0)
	testing.expect_value(t, get_error, Error.None)
	testing.expect(t, ok, "nested constant remains addressable")
	testing.expect_value(t, found, inner)
	data := (^Artifact_Data)(artifact)
	data.array_elements[1].value = outer
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
	data.array_elements[1].value = inner
	data.array_constants[1].start = 0
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
}

@(test)
array_constants_support_deep_distinct_types :: proc(t: ^testing.T) {
	artifact, err := create_artifact(context.allocator)
	testing.expect_value(t, err, Error.None)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	array, _ := artifact_array(artifact, integer, 1)
	for _ in 0..<70 {
		array, err = artifact_distinct(artifact, array)
		testing.expect_value(t, err, Error.None)
	}
	one, _ := artifact_constant_integer(artifact, integer, "1")
	constant, make_error := artifact_constant_array(artifact, array, []Array_Constant_Element{{0, one}})
	testing.expect_value(t, make_error, Error.None)
	value, found, get_error := array_constant_element(artifact, constant, 0)
	testing.expect_value(t, get_error, Error.None)
	testing.expect(t, found, "deeply wrapped array element found")
	testing.expect_value(t, value, one)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
uniform_array_constant_reuses_one_element :: proc(t: ^testing.T) {
	artifact, err := create_artifact(context.allocator)
	testing.expect_value(t, err, Error.None)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	array, _ := artifact_array(artifact, integer, 1_000_000)
	zero, _ := artifact_constant_integer(artifact, integer, "0")
	wrong, _ := artifact_constant_boolean(artifact, boolean, "false")
	_, bad_type := artifact_constant_array_fill(artifact, array, wrong)
	testing.expect_value(t, bad_type, Error.Invalid_Type)
	_, bad_id := artifact_constant_array_fill(artifact, array, 0)
	testing.expect_value(t, bad_id, Error.Invalid_Constant)
	filled, make_error := artifact_constant_array_fill(artifact, array, zero)
	testing.expect_value(t, make_error, Error.None)
	indices := [?]u64{0, 999_999}
	for index in indices {
		value, found, get_error := array_constant_element(artifact, filled, index)
		testing.expect_value(t, get_error, Error.None)
		testing.expect(t, found, "filled element found")
		testing.expect_value(t, value, zero)
	}
	data := (^Artifact_Data)(artifact)
	testing.expect_value(t, len(data.array_elements), 0)
	data.array_constants[0].fill = filled
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
	data.array_constants[0].fill = wrong
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
	data.array_constants[0].fill = zero
	testing.expect_value(t, publish_artifact(artifact), Error.None)
	_, published := artifact_constant_array_fill(artifact, array, zero)
	testing.expect_value(t, published, Error.Published)
}
