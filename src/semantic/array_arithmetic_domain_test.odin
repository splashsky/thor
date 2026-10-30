package semantic

import "core:mem"
import "core:testing"

@(test)
array_arithmetic_pairs_check_leaf_domains :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	word, _ := artifact_type(artifact, .String)
	ptr, _ := artifact_pointer(artifact, i32)
	enumeration := operator_enum(t, artifact, "0", "3")
	low := operator_const(t, artifact, 0, "0")
	high := operator_const(t, artifact, 0, "3")
	bits, bits_error := artifact_bit_set(artifact, 0, 0, low, high, false, operator_description(), scratch)
	words, _ := artifact_array(artifact, word, 2)
	pointers, _ := artifact_array(artifact, ptr, 2)
	nested, _ := artifact_array(artifact, pointers, 2)
	enums, _ := artifact_array(artifact, enumeration, 2)
	sets, _ := artifact_array(artifact, bits, 2)
	if boolean == 0 || words == 0 || pointers == 0 || nested == 0 || enums == 0 || sets == 0 || bits_error != .None {return}
	for typ in ([5]Type_ID{words, pointers, nested, enums, sets}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Rem, {type = typ}, {type = typ}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
	}
	for typ in ([3]Type_ID{words, pointers, nested}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Sub, {type = typ}, {type = typ}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '-' is only allowed with numeric expressions")
	}
	diagnostics: operator_case
	_, count, err := check_binary_wide(artifact, .Mul, {type = sets}, {type = sets}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '*' is not allowed with bit sets")
}

@(test)
string_array_add_checks_leading_constant :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	word, _ := artifact_type(artifact, .String)
	array, _ := artifact_array(artifact, word, 2)
	constant, const_error := artifact_constant_array(artifact, array, nil)
	if boolean == 0 || array == 0 || const_error != .None {return}
	variable := Operand{type = array}
	known := Operand{type = array, constant = constant}
	for rhs in ([2]Operand{variable, known}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Add, variable, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "String concatenation is only allowed with constant strings")
	}
	for rhs in ([2]Operand{variable, known}) {
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Add, known, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
	}
}

@(test)
array_string_and_pointer_scalar_domains :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	word, _ := artifact_type(artifact, .String)
	ptr, _ := artifact_pointer(artifact, i32)
	words, _ := artifact_array(artifact, word, 2)
	pointers, _ := artifact_array(artifact, ptr, 2)
	if boolean == 0 || words == 0 || pointers == 0 {return}
	for pair in ([2][2]Type_ID{{words, word}, {pointers, ptr}}) {
		for op in ([3]Binary_Op{.Add, .Rem, .Bit_And}) {
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, op, {type = pair[0]}, {type = pair[1]}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
		}
		diagnostics: operator_case
		result, count, err := check_binary_wide(artifact, .Eq, {type = pair[0]}, {type = pair[1]}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 0)
		testing.expect_value(t, result.type, boolean)
	}
}

@(test)
array_untyped_string_scalar_checks :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	word, _ := artifact_type(artifact, .String)
	array, _ := artifact_array(artifact, word, 2)
	literal, _ := artifact_constant_string(artifact, 0, "x")
	typed, _ := artifact_constant_string(artifact, word, "x")
	known, _ := artifact_constant_array(artifact, array, nil)
	if boolean == 0 || array == 0 || literal == 0 || typed == 0 || known == 0 {return}
	for reverse in ([2]bool{false, true}) {
		lhs, rhs := Operand{type = array}, Operand{constant = literal}
		if reverse {lhs, rhs = rhs, lhs}
		for op in ([2]Binary_Op{.Eq, .Ne}) {
			diagnostics: operator_case
			_, count, err := check_binary_wide(artifact, op, lhs, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
		}
		diagnostics: operator_case
		_, count, err := check_binary_wide(artifact, .Add, lhs, rhs, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
	}
	known_left: operator_case
	_, known_count, known_error := check_binary_wide(artifact, .Add, {type = array, constant = known}, {constant = literal}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, known_left.messages[:], known_left.labels[:], known_left.text[:])
	testing.expect_value(t, known_error, Error.None)
	testing.expect_value(t, known_count, 0)
	typed_left: operator_case
	_, typed_count, typed_error := check_binary_wide(artifact, .Add, {type = word, constant = typed}, {type = array}, boolean, {1, 8, 9}, {1, 5, 10}, {1, 5, 6}, {1, 9, 10}, "a", "b", operator_description(), scratch, typed_left.messages[:], typed_left.labels[:], typed_left.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_count, 1)
}
