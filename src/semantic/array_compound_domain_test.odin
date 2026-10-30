package semantic

import "core:testing"
import "core:mem"

@(test)
array_compound_operator_domains :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	f32, _ := artifact_float(artifact, 32)
	booleans, _ := artifact_array(artifact, boolean, 2)
	nested, _ := artifact_array(artifact, booleans, 2)
	floats, _ := artifact_array(artifact, f32, 2)
	if boolean == 0 || f32 == 0 || booleans == 0 || nested == 0 || floats == 0 {return}
	for typ in ([2]Type_ID{booleans, nested}) {
		targets := [?]Assign_Target{declare_target("a", typ, true)}
		values := [?]Declare_Value{{value = {type = typ}, spelling = "b"}}
		for op in ([2]Assign_Op{.Bit_And, .Bit_Or}) {
			diagnostics: declare_case
			count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
		}
		for op in ([5]Assign_Op{.Add, .Sub, .Mul, .Quo, .Rem}) {
			diagnostics: declare_case
			count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
			testing.expect_value(t, diagnostics.messages[0].primary.start, u64(8))
			testing.expect_value(t, diagnostics.messages[0].primary.end, u64(8))
		}
	}
	targets := [?]Assign_Target{declare_target("a", floats, true)}
	values := [?]Declare_Value{{value = {type = floats}, spelling = "b"}}
	diagnostics: declare_case
	count, err := check_assign(artifact, targets[:], values[:], false, .Rem, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '%=' is only allowed with integers")
}

@(test)
boolean_array_compound_broadcast :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	sized, _ := artifact_boolean(artifact, 32)
	array, _ := artifact_array(artifact, boolean, 2)
	nested, _ := artifact_array(artifact, array, 2)
	truth, _ := artifact_constant_boolean(artifact, 0, "true")
	if boolean == 0 || sized == 0 || array == 0 || nested == 0 || truth == 0 {return}
	scalars := [?]Operand{{constant = truth}, {type = boolean}, {type = boolean, boolean_result = true}}
	for typ in ([2]Type_ID{array, nested}) {
		targets := [?]Assign_Target{declare_target("a", typ, true)}
		for scalar in scalars {
			values := [?]Declare_Value{{value = scalar, spelling = "b"}}
			for op in ([2]Assign_Op{.Bit_And, .Bit_Or}) {
				diagnostics: declare_case
				count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
				testing.expect_value(t, err, Error.None)
				testing.expect_value(t, count, 0)
			}
			for op in ([2]Assign_Op{.Add, .Rem}) {
				diagnostics: declare_case
				count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
				testing.expect_value(t, err, Error.None)
				testing.expect_value(t, count, 1)
			}
		}
	}
	targets := [?]Assign_Target{declare_target("a", array, true)}
	values := [?]Declare_Value{{value = {type = sized}, spelling = "b"}}
	diagnostics: declare_case
	count, err := check_assign(artifact, targets[:], values[:], false, .Bit_And, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
}

@(test)
typed_numeric_array_compound_broadcast :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	i16, _ := artifact_integer(artifact, true, 16)
	f32, _ := artifact_float(artifact, 32)
	integers, _ := artifact_array(artifact, i32, 2)
	nested, _ := artifact_array(artifact, integers, 2)
	floats, _ := artifact_array(artifact, f32, 2)
	if i32 == 0 || i16 == 0 || f32 == 0 || integers == 0 || nested == 0 || floats == 0 {return}
	for typ in ([2]Type_ID{integers, nested}) {
		targets := [?]Assign_Target{declare_target("a", typ, true)}
		values := [?]Declare_Value{{value = {type = i32}, spelling = "v"}}
		for op in ([7]Assign_Op{.Add, .Sub, .Mul, .Quo, .Rem, .Bit_And, .Bit_Or}) {
			diagnostics: declare_case
			count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
		}
	}
	targets := [?]Assign_Target{declare_target("a", floats, true)}
	values := [?]Declare_Value{{value = {type = f32}, spelling = "v"}}
	for op in ([3]Assign_Op{.Rem, .Bit_And, .Bit_Or}) {
		diagnostics: declare_case
		count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
	}
	bad := [?]Declare_Value{{value = {type = i16}, spelling = "v"}}
	diagnostics: declare_case
	count, err := check_assign(artifact, targets[:], bad[:], false, .Add, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
}

@(test)
float_array_untyped_compound_remainder :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	array, _ := artifact_array(artifact, f32, 2)
	nested, _ := artifact_array(artifact, array, 2)
	if f32 == 0 || array == 0 || nested == 0 {return}
	for typ in ([2]Type_ID{array, nested}) {
		targets := [?]Assign_Target{declare_target("a", typ, true)}
		values := [?]Declare_Value{declare_value(t, artifact, "2")}
		diagnostics: declare_case
		count, err := check_assign(artifact, targets[:], values[:], false, .Rem, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%=' is only allowed with integers")
	}
}

@(test)
array_compound_bitwise_pairs :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	enumeration := operator_enum(t, artifact, "0", "3")
	low := operator_const(t, artifact, 0, "0")
	high := operator_const(t, artifact, 0, "3")
	bits, bits_error := artifact_bit_set(artifact, 0, 0, low, high, false, operator_description(), scratch)
	ints, _ := artifact_array(artifact, i32, 2)
	nested, _ := artifact_array(artifact, ints, 2)
	enums, _ := artifact_array(artifact, enumeration, 2)
	sets, _ := artifact_array(artifact, bits, 2)
	if nested == 0 || enums == 0 || sets == 0 || bits_error != .None {return}
	for typ in ([3]Type_ID{nested, enums, sets}) {
		targets := [?]Assign_Target{declare_target("a", typ, true)}
		values := [?]Declare_Value{{value = {type = typ}, spelling = "b"}}
		for op in ([2]Assign_Op{.Bit_And, .Bit_Or}) {
			diagnostics: declare_case
			count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
		}
	}
}

@(test)
array_compound_arithmetic_pairs_check_leaf_domains :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	word, _ := artifact_type(artifact, .String)
	ptr, _ := artifact_pointer(artifact, i32)
	enumeration := operator_enum(t, artifact, "0", "3")
	low := operator_const(t, artifact, 0, "0")
	high := operator_const(t, artifact, 0, "3")
	bits, bits_error := artifact_bit_set(artifact, 0, 0, low, high, false, operator_description(), scratch)
	words, _ := artifact_array(artifact, word, 2)
	pointers, _ := artifact_array(artifact, ptr, 2)
	enums, _ := artifact_array(artifact, enumeration, 2)
	sets, _ := artifact_array(artifact, bits, 2)
	if words == 0 || pointers == 0 || enums == 0 || sets == 0 || bits_error != .None {return}
	for typ in ([4]Type_ID{words, pointers, enums, sets}) {
		targets := [?]Assign_Target{declare_target("a", typ, true)}
		values := [?]Declare_Value{{value = {type = typ}, spelling = "b"}}
		diagnostics: declare_case
		count, err := check_assign(artifact, targets[:], values[:], false, .Rem, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%=' is only allowed with integers")
	}
	for typ in ([2]Type_ID{words, pointers}) {
		targets := [?]Assign_Target{declare_target("a", typ, true)}
		values := [?]Declare_Value{{value = {type = typ}, spelling = "b"}}
		diagnostics: declare_case
		count, err := check_assign(artifact, targets[:], values[:], false, .Sub, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '-=' is only allowed with numeric expressions")
	}
	targets := [?]Assign_Target{declare_target("a", sets, true)}
	values := [?]Declare_Value{{value = {type = sets}, spelling = "b"}}
	diagnostics: declare_case
	count, err := check_assign(artifact, targets[:], values[:], false, .Mul, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '*=' is not allowed with bit sets")
}

@(test)
array_compound_enum_and_bitset_scalar_broadcast :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	enumeration := operator_enum(t, artifact, "0", "3")
	low := operator_const(t, artifact, 0, "0")
	high := operator_const(t, artifact, 0, "3")
	bits, bits_error := artifact_bit_set(artifact, 0, 0, low, high, false, operator_description(), scratch)
	enums, _ := artifact_array(artifact, enumeration, 2)
	sets, _ := artifact_array(artifact, bits, 2)
	if enums == 0 || sets == 0 || bits_error != .None {return}
	for pair in ([2][2]Type_ID{{enums, enumeration}, {sets, bits}}) {
		targets := [?]Assign_Target{declare_target("a", pair[0], true)}
		values := [?]Declare_Value{{value = {type = pair[1]}, spelling = "b"}}
		for op in ([3]Assign_Op{.Add, .Sub, .Bit_And}) {
			diagnostics: declare_case
			count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 0)
		}
		diagnostics: declare_case
		count, err := check_assign(artifact, targets[:], values[:], false, .Rem, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, count, 1)
		testing.expect_value(t, diagnostics.messages[0].message, "Operator '%=' is only allowed with integers")
	}
	targets := [?]Assign_Target{declare_target("a", sets, true)}
	values := [?]Declare_Value{{value = {type = bits}, spelling = "b"}}
	diagnostics: declare_case
	count, err := check_assign(artifact, targets[:], values[:], false, .Mul, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '*=' is not allowed with bit sets")
}

@(test)
array_compound_string_scalar_domains :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	word, _ := artifact_type(artifact, .String)
	array, _ := artifact_array(artifact, word, 2)
	literal, _ := artifact_constant_string(artifact, 0, "x")
	if word == 0 || array == 0 || literal == 0 {return}
	targets := [?]Assign_Target{declare_target("a", array, true)}
	for scalar in ([2]Operand{{type = word}, {constant = literal}}) {
		values := [?]Declare_Value{{value = scalar, spelling = "b"}}
		for op in ([3]Assign_Op{.Add, .Rem, .Bit_And}) {
			diagnostics: declare_case
			count, err := check_assign(artifact, targets[:], values[:], false, op, {1, 8, 10}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
			testing.expect_value(t, err, Error.None)
			testing.expect_value(t, count, 1)
		}
	}
}
