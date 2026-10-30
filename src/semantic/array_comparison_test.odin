package semantic

import "core:mem"
import "core:testing"

@(test)
array_comparison_requires_comparable_elements :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	any_type, _ := artifact_type(artifact, .Any)
	slice, _ := artifact_slice(artifact, integer)
	slices, _ := artifact_array(artifact, slice, 2)
	zero_slices, _ := artifact_array(artifact, slice, 0)
	long_slices, _ := artifact_array(artifact, slice, 3)
	anys, _ := artifact_array(artifact, any_type, 2)
	long_anys, _ := artifact_array(artifact, any_type, 3)
	nested, _ := artifact_array(artifact, slices, 2)
	pointer, _ := artifact_pointer(artifact, slice)
	pointers, _ := artifact_array(artifact, pointer, 2)
	if boolean == 0 || slices == 0 || zero_slices == 0 || long_slices == 0 || anys == 0 || nested == 0 || pointers == 0 {return}
	for typ in ([4]Type_ID{slices, zero_slices, anys, nested}) {
		for op in ([3]Binary_Op{.Eq, .Ne, .Lt}) {
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, op, {type = typ}, {type = typ}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
			testing.expect_value(t, diagnostics.messages[0].primary.start, u64(5))
			testing.expect_value(t, diagnostics.messages[0].primary.end, u64(12))
		}
	}
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Eq, {type = slices}, {type = slices}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot compare expression. Type '[2][]int' is not simply comparable, so operator '==' is not defined for it.")
	scalar: operator_case
	_, scalar_count, scalar_error := check_binary_wide(artifact, .Eq, {type = slices}, {type = slice}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, scalar.messages[:], scalar.labels[:], scalar.text[:])
	testing.expect_value(t, scalar_error, Error.None)
	testing.expect_value(t, scalar_count, 1)
	testing.expect_value(t, scalar.messages[0].message, "Cannot compare expression. Type '[2][]int' is not simply comparable, so operator '==' is not defined for it.")
	reversed: operator_case
	_, reversed_count, reversed_error := check_binary_wide(artifact, .Lt, {type = slice}, {type = slices}, boolean, {1, 8, 9}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "b", "a", operator_description(), scratch, reversed.messages[:], reversed.labels[:], reversed.text[:])
	testing.expect_value(t, reversed_error, Error.None)
	testing.expect_value(t, reversed_count, 1)
	testing.expect_value(t, reversed.messages[0].message, "Cannot compare expression. Type '[]int' is not simply comparable, so operator '<' is not defined for it.")
	any_scalar: operator_case
	_, any_count, any_error := check_binary_wide(artifact, .Eq, {type = anys}, {type = any_type}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, any_scalar.messages[:], any_scalar.labels[:], any_scalar.text[:])
	testing.expect_value(t, any_error, Error.None)
	testing.expect_value(t, any_count, 1)
	testing.expect_value(t, any_scalar.messages[0].message, "Cannot compare expression. Type '[2]any' is not simply comparable, so operator '==' is not defined for it.")
	any_mismatch: operator_case
	_, any_mismatch_count, any_mismatch_error := check_binary_wide(artifact, .Eq, {type = slices}, {type = long_anys}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, any_mismatch.messages[:], any_mismatch.labels[:], any_mismatch.text[:])
	testing.expect_value(t, any_mismatch_error, Error.None)
	testing.expect_value(t, any_mismatch_count, 1)
	testing.expect_value(t, any_mismatch.messages[0].message, "Cannot compare expression. Type '[2][]int' is not simply comparable, so operator '==' is not defined for it.")
	any_right: operator_case
	_, any_right_count, any_right_error := check_binary_wide(artifact, .Eq, {type = integer}, {type = long_anys}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, any_right.messages[:], any_right.labels[:], any_right.text[:])
	testing.expect_value(t, any_right_error, Error.None)
	testing.expect_value(t, any_right_count, 1)
	testing.expect_value(t, any_right.messages[0].message, "Cannot compare expression. Type '[3]any' is not simply comparable, so operator '==' is not defined for it.")
	literal, _ := artifact_constant_string(artifact, 0, "x")
	any_string: operator_case
	_, string_count, string_error := check_binary_wide(artifact, .Lt, {constant = literal}, {type = anys}, boolean, {1, 8, 9}, {1, 5, 14}, {1, 5, 8}, {1, 11, 12}, "\"x\"", "a", operator_description(), scratch, any_string.messages[:], any_string.labels[:], any_string.text[:])
	testing.expect_value(t, string_error, Error.None)
	testing.expect_value(t, string_count, 1)
	testing.expect_value(t, any_string.messages[0].message, "Cannot compare expression. Type '[2]any' is not simply comparable, so operator '<' is not defined for it.")
	nil_compare: operator_case
	_, nil_count, nil_error := check_nil_comparison(artifact, .Eq, {type = slices}, "a", "nil", boolean, {1, 8, 10}, {1, 5, 14}, {1, 5, 6}, {1, 11, 14}, false, false, operator_description(), scratch, nil_compare.messages[:], nil_compare.labels[:], nil_compare.text[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, nil_count, 1)
	testing.expect_value(t, nil_compare.messages[0].message, "Cannot compare expression. Type '[2][]int' is not simply comparable, so operator '==' is not defined for it.")
	pointer_nil: operator_case
	pointer_result, pointer_count, pointer_error := check_nil_comparison(artifact, .Eq, {type = pointers}, "a", "nil", boolean, {1, 8, 10}, {1, 5, 14}, {1, 5, 6}, {1, 11, 14}, false, false, operator_description(), scratch, pointer_nil.messages[:], pointer_nil.labels[:], pointer_nil.text[:])
	testing.expect_value(t, pointer_error, Error.None)
	testing.expect_value(t, pointer_count, 0)
	testing.expect_value(t, pointer_result.type, boolean)
	pointer_order: operator_case
	_, order_count, order_error := check_nil_comparison(artifact, .Lt, {type = pointers}, "a", "nil", boolean, {1, 8, 9}, {1, 5, 14}, {1, 5, 6}, {1, 11, 14}, true, false, operator_description(), scratch, pointer_order.messages[:], pointer_order.labels[:], pointer_order.text[:])
	testing.expect_value(t, order_error, Error.None)
	testing.expect_value(t, order_count, 1)
	testing.expect_value(t, pointer_order.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types '[2]^[]int' and '[2]^[]int'.")
	mismatch: operator_case
	_, mismatch_count, mismatch_error := check_binary_wide(artifact, .Eq, {type = slices}, {type = long_slices}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, mismatch.messages[:], mismatch.labels[:], mismatch.text[:])
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_count, 1)
	testing.expect_value(t, mismatch.messages[0].message, "Cannot compare expression. Mismatched types '[2][]int' and '[3][]int'.")
	good: operator_case
	_, good_count, good_error := check_binary_wide(artifact, .Eq, {type = pointers}, {type = pointers}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, good.messages[:], good.labels[:], good.text[:])
	testing.expect_value(t, good_error, Error.None)
	testing.expect_value(t, good_count, 0)
}

@(test)
array_struct_scalar_comparison :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", scope, .Variable, integer, false, {})
	structure, _ := artifact_struct(artifact, scope)
	array, _ := artifact_array(artifact, structure, 2)
	for reverse in ([2]bool{false, true}) {
		left, right := array, structure
		if reverse {left, right = right, left}
		for op in ([2]Binary_Op{.Eq, .Ne}) {
			diagnostics: operator_case
			result, count, err := check_binary_wide(artifact, op, {type = left}, {type = right}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
			testing.expect_value(t, result.type, boolean)
		}
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Lt, {type = left}, {type = right}, boolean, {1, 8, 9}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
	}
}

@(test)
array_union_and_proc_scalar_equality :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	union_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "item", union_scope, .Variable, integer, false, {})
	union_type, _ := artifact_union(artifact, union_scope)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	procedure, _ := artifact_proc(artifact, params, results, "odin")
	for leaf in ([2]Type_ID{union_type, procedure}) {
		array, _ := artifact_array(artifact, leaf, 2)
		for reverse in ([2]bool{false, true}) {
			left, right := array, leaf
			if reverse {left, right = right, left}
			for op in ([2]Binary_Op{.Eq, .Ne}) {
				diagnostics: operator_case
				result, count, err := check_binary_wide(artifact, op, {type = left}, {type = right}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
				testing.expect_value(t, err, Error.None)
				testing.expect_value(t, count, 0)
				testing.expect_value(t, result.type, boolean)
			}
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, .Lt, {type = left}, {type = right}, boolean, {1, 8, 9}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
		}
	}
}

@(test)
aggregate_comparison_requires_comparable_members :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	slice, _ := artifact_slice(artifact, integer)
	struct_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "xs", struct_scope, .Variable, slice, false, {})
	structure, _ := artifact_struct(artifact, struct_scope)
	union_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "", union_scope, .Variable, slice, false, {})
	union_type, _ := artifact_union(artifact, union_scope)
	for typ in ([2]Type_ID{structure, union_type}) {
		for op in ([2]Binary_Op{.Eq, .Lt}) {
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, op, {type = typ}, {type = typ}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
		}
	}
}

@(test)
anonymous_union_comparisons_use_ordered_variants :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	slice, _ := artifact_slice(artifact, integer)
	left_scope, _ := artifact_scope(artifact, 0, .Block)
	right_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "", left_scope, .Variable, slice, false, {})
	_, _ = artifact_symbol(artifact, "", right_scope, .Variable, slice, false, {})
	left, _ := artifact_union(artifact, left_scope)
	right, _ := artifact_union(artifact, right_scope)
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Eq, {type = left}, {type = right}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot compare expression. Type 'union {[]int}' is not simply comparable, so operator '==' is not defined for it.")
}

@(test)
union_comparison_with_typed_variant :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "", scope, .Variable, integer, false, {})
	union_type, _ := artifact_union(artifact, scope)
	for reverse in ([2]bool{false, true}) {
		left, right := union_type, integer
		if reverse {left, right = right, left}
		diagnostics: operator_case
		result, count, err := check_binary_wide(artifact, .Eq, {type = left}, {type = right}, boolean, {1, 8, 10}, {1, 5, 12}, {1, 5, 6}, {1, 11, 12}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
		testing.expect_value(t, result.type, boolean)
	}
}

@(test)
union_untyped_boolean_prefers_plain_bool :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	sized, _ := artifact_boolean(artifact, 8)
	scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "", scope, .Variable, sized, false, {})
	_, _ = artifact_symbol(artifact, "", scope, .Variable, boolean, false, {})
	union_type, _ := artifact_union(artifact, scope)
	selected, err := union_untyped_variant(artifact, union_type, {class = .Untyped_Bool, text = "true", has_text = true}, operator_description(), scratch)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, selected, boolean)
}

@(test)
union_untyped_comparison_reports_ambiguous_variants :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	b8, _ := artifact_boolean(artifact, 8)
	b16, _ := artifact_boolean(artifact, 16)
	scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "", scope, .Variable, b8, false, {})
	_, _ = artifact_symbol(artifact, "", scope, .Variable, b16, false, {})
	union_type, _ := artifact_union(artifact, scope)
	constant, _ := artifact_constant_boolean(artifact, 0, "true")
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Eq, {type = union_type}, {constant = constant}, boolean, {1, 8, 10}, {1, 5, 15}, {1, 5, 6}, {1, 11, 15}, "u", "true", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	if count == 1 {
		testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'union {b8, b16}' from 'untyped bool'")
		testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
		if len(diagnostics.messages[0].notes) == 2 {
			testing.expect_value(t, diagnostics.messages[0].notes[1], "\t'b8' or 'b16'")
		}
	}
}
