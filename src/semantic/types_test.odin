package semantic

import "../target"
import "core:testing"

@(private="package")
type_integer :: proc(t: ^testing.T, artifact: Artifact) -> Type_ID {
	id, error := artifact_integer(artifact, true, 0)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(test)
integer_widths_resolve_against_target :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	pointer_sized := type_integer(t, artifact)
	fixed, _ := artifact_integer(artifact, false, 32)
	float, float_error := artifact_float(artifact, 64)
	testing.expect_value(t, float_error, Error.None)
	_, bad_float := artifact_float(artifact, 24)
	testing.expect_value(t, bad_float, Error.Invalid_Kind)
	_, nullary_integer := artifact_type(artifact, .Integer)
	testing.expect_value(t, nullary_integer, Error.Invalid_Kind)
	if pointer_sized == 0 || fixed == 0 || float == 0 {
		return
	}
	description := target.Description{pointer_bits = 64}
	pointer_info, _ := type_info(artifact, pointer_sized)
	width, width_error := integer_width(pointer_info, description)
	testing.expect_value(t, width_error, Error.None)
	testing.expect_value(t, width, u16(64))
	fixed_info, _ := type_info(artifact, fixed)
	fixed_width, _ := integer_width(fixed_info, description)
	testing.expect_value(t, fixed_width, u16(32))
	float_info, _ := type_info(artifact, float)
	_, float_width_error := integer_width(float_info, description)
	testing.expect_value(t, float_width_error, Error.Invalid_Type)
	_, zero_target := integer_width(pointer_info, target.Description{})
	testing.expect_value(t, zero_target, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
alias_is_transparent_distinct_is_opaque :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := type_integer(t, artifact)
	alias, _ := artifact_alias(artifact, integer)
	second, _ := artifact_alias(artifact, alias)
	named, _ := artifact_distinct(artifact, integer)
	other_named, _ := artifact_distinct(artifact, integer)
	if integer == 0 || alias == 0 || second == 0 || named == 0 || other_named == 0 {
		return
	}
	identity, identity_error := type_identity(artifact, second)
	testing.expect_value(t, identity_error, Error.None)
	testing.expect_value(t, identity, integer)
	same, _ := types_equal(artifact, alias, integer)
	testing.expect(t, same, "aliases equal their underlying type")
	separate, _ := types_equal(artifact, named, integer)
	testing.expect(t, !separate, "distinct bindings never equal their target")
	pair, _ := types_equal(artifact, named, other_named)
	testing.expect(t, !pair, "distinct bindings never equal each other")
	_, dangling := artifact_alias(artifact, 99)
	testing.expect_value(t, dangling, Error.Invalid_Type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
composites_compare_by_structure :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := type_integer(t, artifact)
	boolean, _ := artifact_type(artifact, .Boolean)
	first_pointer, _ := artifact_pointer(artifact, integer)
	second_pointer, _ := artifact_pointer(artifact, integer)
	bool_pointer, _ := artifact_pointer(artifact, boolean)
	first_slice, _ := artifact_slice(artifact, integer)
	second_slice, _ := artifact_slice(artifact, integer)
	array_four, _ := artifact_array(artifact, integer, 4)
	array_five, _ := artifact_array(artifact, integer, 5)
	map_type, _ := artifact_map(artifact, integer, boolean)
	map_swapped, _ := artifact_map(artifact, boolean, integer)
	if first_pointer == 0 || bool_pointer == 0 || first_slice == 0 || array_four == 0 || map_type == 0 {
		return
	}
	pointer_equal, _ := types_equal(artifact, first_pointer, second_pointer)
	testing.expect(t, pointer_equal, "separately built pointers compare equal")
	pointer_unequal, _ := types_equal(artifact, first_pointer, bool_pointer)
	testing.expect(t, !pointer_unequal, "pointers compare by element")
	slice_equal, _ := types_equal(artifact, first_slice, second_slice)
	testing.expect(t, slice_equal, "separately built slices compare equal")
	array_unequal, _ := types_equal(artifact, array_four, array_five)
	testing.expect(t, !array_unequal, "arrays compare by count")
	map_unequal, _ := types_equal(artifact, map_type, map_swapped)
	testing.expect(t, !map_unequal, "maps compare by key and value order")
	cross, _ := types_equal(artifact, first_pointer, first_slice)
	testing.expect(t, !cross, "different constructors never compare equal")
	_, bad_pointer := artifact_pointer(artifact, 99)
	testing.expect_value(t, bad_pointer, Error.Invalid_Type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
aggregates_reuse_member_scopes :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	integer := type_integer(t, artifact)
	boolean, _ := artifact_type(artifact, .Boolean)
	if root == 0 || fields == 0 || integer == 0 || boolean == 0 {
		return
	}
	node, _ := artifact_struct(artifact, fields)
	next_pointer, _ := artifact_pointer(artifact, node)
	if node == 0 || next_pointer == 0 {
		return
	}
	next, next_error := artifact_symbol(artifact, "next", fields, .Variable, next_pointer, false, {})
	value, value_error := artifact_symbol(artifact, "v", fields, .Variable, integer, false, {})
	testing.expect_value(t, next_error, Error.None)
	testing.expect_value(t, value_error, Error.None)
	if next == 0 || value == 0 {
		return
	}
	found, lookup_error := lookup_name(artifact, fields, "next")
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, next)
	second, _ := artifact_struct(artifact, fields)
	same, _ := types_equal(artifact, node, second)
	testing.expect(t, !same, "separately declared aggregates are nominally distinct")
	self_equal, _ := types_equal(artifact, node, node)
	testing.expect(t, self_equal, "a type always equals itself")
	tagged, tagged_error := artifact_union(artifact, fields)
	testing.expect_value(t, tagged_error, Error.None)
	testing.expect(t, tagged != 0, "union construction must succeed")
	_, bad_struct := artifact_struct(artifact, 99)
	testing.expect_value(t, bad_struct, Error.Invalid_Scope)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
procedure_types_carry_signatures :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	integer := type_integer(t, artifact)
	boolean, _ := artifact_type(artifact, .Boolean)
	if root == 0 || params == 0 || results == 0 || integer == 0 || boolean == 0 {
		return
	}
	first, _ := artifact_symbol(artifact, "a", params, .Variable, integer, false, {})
	out, _ := artifact_symbol(artifact, "ok", results, .Variable, boolean, false, {})
	if first == 0 || out == 0 {
		return
	}
	sig, sig_error := artifact_proc(artifact, params, results, "odin")
	testing.expect_value(t, sig_error, Error.None)
	plain, _ := artifact_proc(artifact, params, results, "")
	if sig == 0 || plain == 0 {
		return
	}
	same, _ := types_equal(artifact, sig, plain)
	testing.expect(t, !same, "separately built signatures are nominally distinct")
	self_equal, _ := types_equal(artifact, sig, sig)
	testing.expect(t, self_equal, "a type always equals itself")
	info, _ := type_info(artifact, sig)
	testing.expect_value(t, info.params, params)
	testing.expect_value(t, info.results, results)
	_, bad_params := artifact_proc(artifact, 99, results, "odin")
	testing.expect_value(t, bad_params, Error.Invalid_Scope)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
publish_catches_type_corruption :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := type_integer(t, artifact)
	pointer, _ := artifact_pointer(artifact, integer)
	if integer == 0 || pointer == 0 {
		return
	}
	data := (^Artifact_Data)(artifact)
	data.types[int(pointer) - 1].elem_a = 99
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
	data.types[int(pointer) - 1].elem_a = integer
	data.types[int(integer) - 1].kind = .Invalid
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
	data.types[int(integer) - 1].kind = .Integer
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
