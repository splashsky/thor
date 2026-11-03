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
named_types_support_recursive_indirection :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	name, reserve_error := artifact_reserve_named(artifact)
	testing.expect_value(t, reserve_error, Error.None)
	other, _ := artifact_reserve_named(artifact)
	pointer, pointer_error := artifact_pointer(artifact, name)
	testing.expect_value(t, pointer_error, Error.None)
	_, field_error := artifact_symbol(artifact, "next", fields, .Variable, pointer, false, {})
	testing.expect_value(t, field_error, Error.None)
	record, _ := artifact_struct(artifact, fields)
	testing.expect_value(t, artifact_complete_named(artifact, name, record), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, other, record), Error.None)
	equal, equal_error := types_equal(artifact, name, other)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	equal, equal_error = types_equal(artifact, name, name)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
named_type_completion_rejects_direct_cycles_and_incomplete_publication :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	first, _ := artifact_reserve_named(artifact)
	second, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
	testing.expect_value(t, artifact_complete_named(artifact, first, first), Error.Invalid_Value)
	testing.expect_value(t, artifact_complete_named(artifact, first, second), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, second, first), Error.Invalid_Value)
	integer := type_integer(t, artifact)
	testing.expect_value(t, artifact_complete_named(artifact, second, integer), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, first, integer), Error.Invalid_Value)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
named_inline_cycles_cannot_be_published :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	name, _ := artifact_reserve_named(artifact)
	array, _ := artifact_array(artifact, name, 1)
	_, _ = artifact_symbol(artifact, "next", fields, .Variable, array, false, {})
	record, _ := artifact_struct(artifact, fields)
	testing.expect_value(t, artifact_complete_named(artifact, name, record), Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Value)
}

@(test)
named_cycles_detect_fields_added_after_the_base :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	record, _ := artifact_struct(artifact, fields)
	name, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, name, record), Error.None)
	_, _ = artifact_symbol(artifact, "next", fields, .Variable, name, false, {})
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Value)
}

@(test)
named_cycle_validation_ignores_nonfield_members :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	name, _ := artifact_reserve_named(artifact)
	record, _ := artifact_struct(artifact, fields)
	_, _ = artifact_symbol(artifact, "T", fields, .Type_Name, name, false, {})
	testing.expect_value(t, artifact_complete_named(artifact, name, record), Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
fork_preserves_named_reservations :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	name, _ := artifact_reserve_named(artifact)
	copy, fork_error := fork_artifact(artifact, context.allocator)
	testing.expect_value(t, fork_error, Error.None)
	if copy == nil {return}
	defer destroy_artifact(&copy)
	integer := type_integer(t, copy)
	testing.expect_value(t, artifact_complete_named(copy, name, integer), Error.None)
	testing.expect_value(t, publish_artifact(copy), Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.Dangling_Reference)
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
procedures_compare_structurally :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := type_integer(t, artifact)
	float, _ := artifact_float(artifact, 64)
	if integer == 0 || float == 0 {
		return
	}
	first := call_proc(t, artifact, {"x"}, {integer}, {""}, 0)
	renamed := call_proc(t, artifact, {"y"}, {integer}, {""}, 0)
	wider := call_proc(t, artifact, {"x"}, {float}, {""}, 0)
	if first == 0 || renamed == 0 || wider == 0 {
		return
	}
	same, _ := types_equal(artifact, first, renamed)
	testing.expect(t, same, "separately declared identical signatures compare equal despite parameter names")
	different, _ := types_equal(artifact, first, wider)
	testing.expect(t, !different, "signatures over different parameter types never compare equal")
	root, _ := artifact_scope(artifact, 0, .Package)
	bare_params, _ := artifact_scope(artifact, root, .Block)
	bare_results, _ := artifact_scope(artifact, root, .Block)
	c_params, _ := artifact_scope(artifact, root, .Block)
	c_results, _ := artifact_scope(artifact, root, .Block)
	if root == 0 || bare_params == 0 || bare_results == 0 || c_params == 0 || c_results == 0 {
		return
	}
	bare_symbol, bare_symbol_error := artifact_symbol(artifact, "x", bare_params, .Variable, integer, false, {})
	if !testing.expect_value(t, bare_symbol_error, Error.None) || bare_symbol == 0 {
		return
	}
	c_symbol, c_symbol_error := artifact_symbol(artifact, "x", c_params, .Variable, integer, false, {})
	if !testing.expect_value(t, c_symbol_error, Error.None) || c_symbol == 0 {
		return
	}
	bare, bare_error := artifact_proc(artifact, bare_params, bare_results, "")
	cdecl, cdecl_error := artifact_proc(artifact, c_params, c_results, "\"c\"")
	defaulted, defaulted_error := artifact_proc(artifact, bare_params, bare_results, "odin")
	if !testing.expect_value(t, bare_error, Error.None) || bare == 0 {
		return
	}
	if !testing.expect_value(t, cdecl_error, Error.None) || cdecl == 0 {
		return
	}
	if !testing.expect_value(t, defaulted_error, Error.None) || defaulted == 0 {
		return
	}
	other_conv, _ := types_equal(artifact, bare, cdecl)
	testing.expect(t, !other_conv, "differing calling conventions never compare equal")
	spelled, _ := types_equal(artifact, bare, defaulted)
	testing.expect(t, spelled, "an empty convention spells the default and compares equal")
	wrapped, _ := artifact_distinct(artifact, first)
	veiled, _ := types_equal(artifact, wrapped, first)
	testing.expect(t, !veiled, "distinct procedures stay opaque despite matching signatures")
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
matrices_compare_by_shape_and_render_structurally :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	float, _ := artifact_float(artifact, 32)
	integer := type_integer(t, artifact)
	first, first_error := artifact_matrix(artifact, float, 2, 2)
	testing.expect_value(t, first_error, Error.None)
	second, _ := artifact_matrix(artifact, float, 2, 2)
	third, _ := artifact_matrix(artifact, float, 2, 3)
	fourth, _ := artifact_matrix(artifact, integer, 2, 2)
	if first == 0 || second == 0 || third == 0 || fourth == 0 {
		return
	}
	same, _ := types_equal(artifact, first, second)
	testing.expect(t, same, "identical matrix shapes compare equal")
	columned, _ := types_equal(artifact, first, third)
	testing.expect(t, !columned, "column counts participate in identity")
	elemed, _ := types_equal(artifact, first, fourth)
	testing.expect(t, !elemed, "element types participate in identity")
	cross, _ := types_equal(artifact, first, integer)
	testing.expect(t, !cross, "matrices never equal their element type")
	_, dangling := artifact_matrix(artifact, 99, 2, 2)
	testing.expect_value(t, dangling, Error.Invalid_Type)
	description := target.Description{pointer_bits = 64}
	rendered, rendered_ok := render_member_type(artifact, first, description, context.allocator)
	testing.expect(t, rendered_ok, "matrix member rendering must succeed")
	testing.expect_value(t, rendered, "matrix[2, 2]f32")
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
	// Procedure identity is structural over parameter/result shape
	// plus normalized convention: the reference accepts `g == h`
	// for separately declared `P`/`Q` aliases and treats a bare
	// `proc` as `proc "odin"`, so these two builds compare equal.
	same, _ := types_equal(artifact, sig, plain)
	testing.expect(t, same, "bare proc matches an explicit odin convention")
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

@(test)
shapes_match_identical_signatures :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer := type_integer(t, artifact)
	if root == 0 || integer == 0 {
		return
	}
	first_params, _ := artifact_scope(artifact, root, .Block)
	first_results, _ := artifact_scope(artifact, root, .Block)
	second_params, _ := artifact_scope(artifact, root, .Block)
	second_results, _ := artifact_scope(artifact, root, .Block)
	first_arg, _ := artifact_symbol(artifact, "a", first_params, .Variable, integer, false, {})
	first_out, _ := artifact_symbol(artifact, "ok", first_results, .Variable, integer, false, {})
	second_arg, _ := artifact_symbol(artifact, "b", second_params, .Variable, integer, false, {})
	second_out, _ := artifact_symbol(artifact, "ok", second_results, .Variable, integer, false, {})
	if first_arg == 0 || first_out == 0 || second_arg == 0 || second_out == 0 {
		return
	}
	first, first_error := artifact_proc(artifact, first_params, first_results, "odin")
	second, second_error := artifact_proc(artifact, second_params, second_results, "c")
	if !testing.expect_value(t, first_error, Error.None) ||
		!testing.expect_value(t, second_error, Error.None) || first == 0 || second == 0 {
		return
	}
	params, results, match_error := proc_shape_match(artifact, first, second)
	testing.expect_value(t, match_error, Error.None)
	testing.expect_value(t, params, true)
	testing.expect_value(t, results, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
shapes_split_params_results :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer := type_integer(t, artifact)
	wide, wide_error := artifact_integer(artifact, true, 64)
	if root == 0 || integer == 0 {
		return
	}
	if !testing.expect_value(t, wide_error, Error.None) || wide == 0 {
		return
	}
	plain_params, _ := artifact_scope(artifact, root, .Block)
	plain_results, _ := artifact_scope(artifact, root, .Block)
	wide_results, _ := artifact_scope(artifact, root, .Block)
	plain_arg, _ := artifact_symbol(artifact, "a", plain_params, .Variable, integer, false, {})
	plain_out, _ := artifact_symbol(artifact, "ok", plain_results, .Variable, integer, false, {})
	wide_out, _ := artifact_symbol(artifact, "ok", wide_results, .Variable, wide, false, {})
	if plain_arg == 0 || plain_out == 0 || wide_out == 0 {
		return
	}
	plain, _ := artifact_proc(artifact, plain_params, plain_results, "odin")
	changed, _ := artifact_proc(artifact, plain_params, wide_results, "odin")
	if plain == 0 || changed == 0 {
		return
	}
	params, results, match_error := proc_shape_match(artifact, plain, changed)
	testing.expect_value(t, match_error, Error.None)
	testing.expect_value(t, params, true)
	testing.expect_value(t, results, false)
	flipped_params, flipped_results, flipped_error := proc_shape_match(artifact, changed, plain)
	testing.expect_value(t, flipped_error, Error.None)
	testing.expect_value(t, flipped_params, true)
	testing.expect_value(t, flipped_results, false)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
shapes_treat_polys_as_equal :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	integer := type_integer(t, artifact)
	first_var, first_error := artifact_poly(artifact, "T")
	second_var, second_error := artifact_poly(artifact, "U")
	if root == 0 || integer == 0 {
		return
	}
	if !testing.expect_value(t, first_error, Error.None) ||
		!testing.expect_value(t, second_error, Error.None) || first_var == 0 || second_var == 0 {
		return
	}
	first_params, _ := artifact_scope(artifact, root, .Block)
	first_results, _ := artifact_scope(artifact, root, .Block)
	second_params, _ := artifact_scope(artifact, root, .Block)
	second_results, _ := artifact_scope(artifact, root, .Block)
	first_arg, _ := artifact_symbol(artifact, "a", first_params, .Variable, first_var, false, {})
	first_out, _ := artifact_symbol(artifact, "ok", first_results, .Variable, first_var, false, {})
	second_arg, _ := artifact_symbol(artifact, "a", second_params, .Variable, second_var, false, {})
	second_out, _ := artifact_symbol(artifact, "ok", second_results, .Variable, second_var, false, {})
	concrete_params, _ := artifact_scope(artifact, root, .Block)
	concrete_results, _ := artifact_scope(artifact, root, .Block)
	concrete_arg, _ := artifact_symbol(artifact, "a", concrete_params, .Variable, integer, false, {})
	concrete_out, _ := artifact_symbol(artifact, "ok", concrete_results, .Variable, integer, false, {})
	if first_arg == 0 || first_out == 0 || second_arg == 0 || second_out == 0 || concrete_arg == 0 || concrete_out == 0 {
		return
	}
	first, _ := artifact_proc(artifact, first_params, first_results, "odin")
	second, _ := artifact_proc(artifact, second_params, second_results, "odin")
	concrete, _ := artifact_proc(artifact, concrete_params, concrete_results, "odin")
	if first == 0 || second == 0 || concrete == 0 {
		return
	}
	params, results, match_error := proc_shape_match(artifact, first, second)
	testing.expect_value(t, match_error, Error.None)
	testing.expect_value(t, params, true)
	testing.expect_value(t, results, true)
	mixed_params, mixed_results, mixed_error := proc_shape_match(artifact, first, concrete)
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_params, false)
	testing.expect_value(t, mixed_results, false)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
shapes_reject_non_procedures :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := type_integer(t, artifact)
	if integer == 0 {
		return
	}
	params, results, match_error := proc_shape_match(artifact, integer, integer)
	testing.expect_value(t, match_error, Error.None)
	testing.expect_value(t, params, false)
	testing.expect_value(t, results, false)
	zero_params, zero_results, zero_error := proc_shape_match(artifact, 0, integer)
	testing.expect_value(t, zero_error, Error.Invalid_Type)
	testing.expect_value(t, zero_params, false)
	testing.expect_value(t, zero_results, false)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
