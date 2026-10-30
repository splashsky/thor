package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

@(private="package")
cast_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
cast_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

@(test)
offset_query_shapes :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	// Missing arguments report at the call-end point; any other
	// count reports the either-or shape at the first argument.
	none_diagnostics: cast_case
	none_found, none_error := check_offset_of_arity(0, {1, 46, 46}, {1, 36, 37}, none_diagnostics.messages[:], none_diagnostics.labels[:], none_diagnostics.text[:])
	testing.expect_value(t, none_error, Error.None)
	testing.expect_value(t, none_found, 1)
	testing.expect_value(t, none_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, none_diagnostics.messages[0].message, "Too few arguments for 'offset_of', expected 1, got 0")
	testing.expect_value(t, none_diagnostics.messages[0].primary.start, u64(46))
	testing.expect_value(t, none_diagnostics.messages[0].primary.end, u64(46))
	many_diagnostics: cast_case
	many_found, many_error := check_offset_of_arity(3, {1, 70, 70}, {1, 69, 70}, many_diagnostics.messages[:], many_diagnostics.labels[:], many_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, many_diagnostics.messages[0].message, "Expected either 1 or 2 arguments to 'offset_of', in the format of 'offset_of(Type, field)', 'offset_of(value.field)'")
	testing.expect_value(t, many_diagnostics.messages[0].primary.start, u64(69))
	testing.expect_value(t, many_diagnostics.messages[0].primary.end, u64(70))
	// Non-selector arguments, chained selections, type bases,
	// parenthesized non-types, and non-identifier values each
	// name the spelling at fault.
	invalid_diagnostics: cast_case
	invalid_found, invalid_error := check_offset_invalid_expression("S", {1, 69, 70}, invalid_diagnostics.messages[:], invalid_diagnostics.labels[:], invalid_diagnostics.text[:])
	testing.expect_value(t, invalid_error, Error.None)
	testing.expect_value(t, invalid_found, 1)
	testing.expect_value(t, invalid_diagnostics.messages[0].message, "Invalid expression for 'offset_of', 'S' is not a selector expression")
	chained_diagnostics: cast_case
	chained_found, chained_error := check_offset_chained("t.s.a", {1, 96, 101}, chained_diagnostics.messages[:], chained_diagnostics.labels[:], chained_diagnostics.text[:])
	testing.expect_value(t, chained_error, Error.None)
	testing.expect_value(t, chained_found, 1)
	testing.expect_value(t, chained_diagnostics.messages[0].message, "Chained expressions are not allowed for 'offset_of', got 't.s.a'")
	expression_diagnostics: cast_case
	expression_found, expression_error := check_offset_not_expression("S", {1, 69, 70}, expression_diagnostics.messages[:], expression_diagnostics.labels[:], expression_diagnostics.text[:])
	testing.expect_value(t, expression_error, Error.None)
	testing.expect_value(t, expression_found, 1)
	testing.expect_value(t, expression_diagnostics.messages[0].message, "'S' is not an expression but a type")
	expected_diagnostics: cast_case
	expected_found, expected_error := check_offset_expected_type({1, 75, 79}, expected_diagnostics.messages[:], expected_diagnostics.labels[:], expected_diagnostics.text[:])
	testing.expect_value(t, expected_error, Error.None)
	testing.expect_value(t, expected_found, 1)
	testing.expect_value(t, expected_diagnostics.messages[0].message, "Expected a type for 'offset_of'")
	typed_diagnostics: cast_case
	typed_found, typed_error := check_offset_not_type("1", {1, 69, 70}, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "'1' is not a type")
	named_diagnostics: cast_case
	named_found, named_error := check_offset_used_as_type("s", {1, 75, 76}, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named_diagnostics.messages[0].message, "'s' used as a type when not a type")
	identifier_diagnostics: cast_case
	identifier_found, identifier_error := check_offset_expected_identifier({1, 72, 75}, identifier_diagnostics.messages[:], identifier_diagnostics.labels[:], identifier_diagnostics.text[:])
	testing.expect_value(t, identifier_error, Error.None)
	testing.expect_value(t, identifier_found, 1)
	testing.expect_value(t, identifier_diagnostics.messages[0].message, "Expected an identifier for field argument")
	string_diagnostics: cast_case
	string_found, string_error := check_offset_expected_string({1, 82, 85}, string_diagnostics.messages[:], string_diagnostics.labels[:], string_diagnostics.text[:])
	testing.expect_value(t, string_error, Error.None)
	testing.expect_value(t, string_found, 1)
	testing.expect_value(t, string_diagnostics.messages[0].message, "Expected a constant (non-empty) string for field argument")
	embedded_diagnostics: cast_case
	embedded_found, embedded_error := check_offset_embedded("x", "^S", {1, 69, 71}, embedded_diagnostics.messages[:], embedded_diagnostics.labels[:], embedded_diagnostics.text[:])
	testing.expect_value(t, embedded_error, Error.None)
	testing.expect_value(t, embedded_found, 1)
	testing.expect_value(t, embedded_diagnostics.messages[0].message, "Field 'x' is embedded via a pointer in '^S'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
offset_field_missing_suggests :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node, _, _ := select_struct_fixture(t, artifact)
	if node == 0 {
		return
	}
	// Close spellings suggest the direct fields in order; anything
	// else keeps the head-only shape, as do non-struct lookups.
	close_diagnostics: cast_case
	close_found, close_error := check_offset_field_missing("S", "xy", {1, 85, 89}, artifact, node, cast_description(), scratch, close_diagnostics.messages[:], close_diagnostics.labels[:], close_diagnostics.text[:])
	testing.expect_value(t, close_error, Error.None)
	testing.expect_value(t, close_found, 1)
	testing.expect_value(t, close_diagnostics.messages[0].message, "'S' has no field named 'xy'")
	testing.expect_value(t, len(close_diagnostics.messages[0].notes), 3)
	testing.expect_value(t, close_diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean?")
	testing.expect_value(t, close_diagnostics.messages[0].notes[1], "\t\tx")
	testing.expect_value(t, close_diagnostics.messages[0].notes[2], "\t\ty")
	far_diagnostics: cast_case
	far_found, far_error := check_offset_field_missing("S", "zzz", {1, 77, 78}, artifact, node, cast_description(), scratch, far_diagnostics.messages[:], far_diagnostics.labels[:], far_diagnostics.text[:])
	testing.expect_value(t, far_error, Error.None)
	testing.expect_value(t, far_found, 1)
	testing.expect_value(t, far_diagnostics.messages[0].message, "'S' has no field named 'zzz'")
	testing.expect_value(t, len(far_diagnostics.messages[0].notes), 0)
	plain_diagnostics: cast_case
	plain_found, plain_error := check_offset_field_missing("int", "xy", {1, 54, 57}, artifact, 0, cast_description(), scratch, plain_diagnostics.messages[:], plain_diagnostics.labels[:], plain_diagnostics.text[:])
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain_found, 1)
	testing.expect_value(t, plain_diagnostics.messages[0].message, "'int' has no field named 'xy'")
	testing.expect_value(t, len(plain_diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_name_nominal_sides :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, root, .Block)
	made, _ := artifact_struct(artifact, members)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if made == 0 || int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	named_s, _ := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	named_u, _ := artifact_symbol(artifact, "U", root, .Type_Name, tagged, false, {})
	if named_s == 0 || named_u == 0 {
		return
	}
	// Nominal cast goals and sources render by definition.
	diagnostics: cast_case
	_, found, check_error := check_cast(artifact, tagged, Operand{type = made}, "s", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot cast 's' as 'U' from 'S'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_integers_with_representability :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	u8 := operator_int(t, artifact, false, 8)
	f32, _ := artifact_float(artifact, 32)
	if boolean == 0 || i32 == 0 || u8 == 0 || f32 == 0 {
		return
	}
	diagnostics: cast_case
	fits, _, fits_error := check_cast(artifact, i32, Operand{constant = operator_const(t, artifact, 0, "300")}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, fits_error, Error.None)
	testing.expect_value(t, fits.type, i32)
	testing.expect_value(t, operator_text(t, artifact, fits.constant), "300")
	wide_diagnostics: cast_case
	_, wide_found, wide_error := check_cast(artifact, u8, Operand{constant = operator_const(t, artifact, 0, "300")}, "", {}, cast_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Cannot cast '300' as 'u8' from 'untyped integer'")
	typed_wide := Operand{type = i32, constant = operator_const(t, artifact, i32, "300")}
	typed_diagnostics: cast_case
	_, typed_found, typed_error := check_cast(artifact, u8, typed_wide, "", {}, cast_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot cast '300' as 'u8' from 'i32'")
	truthy, _, truthy_error := check_cast(artifact, i32, Operand{constant = operator_bool_const(t, artifact, 0, true)}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, truthy_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, truthy.constant), "1")
	fraction_diagnostics: cast_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	_, fraction_found, fraction_error := check_cast(artifact, i32, Operand{constant = half}, "", {}, cast_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, fraction_diagnostics.messages[0].message, "Cannot cast '3/2' as 'i32' from 'untyped float'")
	pair, _ := artifact_constant_rational(artifact, 0, "20/10")
	entire, _, entire_error := check_cast(artifact, i32, Operand{constant = pair}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, entire_error, Error.None)
	testing.expect_value(t, entire.type, i32)
	flowing := Operand{type = i32}
	runtime_diagnostics: cast_case
	runtime, _, runtime_error := check_cast(artifact, u8, flowing, "", {}, cast_description(), scratch, runtime_diagnostics.messages[:], runtime_diagnostics.labels[:], runtime_diagnostics.text[:])
	testing.expect_value(t, runtime_error, Error.None)
	testing.expect_value(t, runtime.type, u8)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_floats_with_rounding :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f32, _ := artifact_float(artifact, 32)
	f64, _ := artifact_float(artifact, 64)
	if i32 == 0 || f32 == 0 || f64 == 0 {
		return
	}
	diagnostics: cast_case
	seven, _, seven_error := check_cast(artifact, f32, Operand{constant = operator_const(t, artifact, 0, "7")}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, seven_error, Error.None)
	testing.expect_value(t, seven.type, f32)
	seven_info, _ := constant_info(artifact, seven.constant)
	testing.expect_value(t, seven_info.kind, Constant_Kind.Float_Bits)
	testing.expect_value(t, seven_info.payload, u64(0x40E00000))
	wide_diagnostics: cast_case
	_, wide_found, wide_error := check_cast(artifact, f32, Operand{constant = operator_const(t, artifact, 0, "1000000000000000000000000000000000000000")}, "", {}, cast_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM013")
	half_bits, _ := artifact_constant_bits(artifact, f32, 32, 0x40F00000)
	half_diagnostics: cast_case
	_, half_found, half_error := check_cast(artifact, i32, Operand{type = f32, constant = half_bits}, "", {}, cast_description(), scratch, half_diagnostics.messages[:], half_diagnostics.labels[:], half_diagnostics.text[:])
	testing.expect_value(t, half_error, Error.None)
	testing.expect_value(t, half_found, 1)
	testing.expect_value(t, half_diagnostics.messages[0].message, "Cannot cast '15/2' as 'i32' from 'f32'")
	whole_bits, _ := artifact_constant_bits(artifact, f32, 32, 0x40E00000)
	whole, _, whole_error := check_cast(artifact, i32, Operand{type = f32, constant = whole_bits}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, whole.constant), "7")
	widened, _, widened_error := check_cast(artifact, f64, Operand{type = f32, constant = half_bits}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, widened_error, Error.None)
	widened_info, _ := constant_info(artifact, widened.constant)
	testing.expect_value(t, widened_info.payload, u64(0x401E000000000000))
	nan_bits, _ := artifact_constant_bits(artifact, f32, 32, 0x7FC00000)
	nan_diagnostics: cast_case
	_, nan_found, nan_error := check_cast(artifact, i32, Operand{type = f32, constant = nan_bits}, "", {}, cast_description(), scratch, nan_diagnostics.messages[:], nan_diagnostics.labels[:], nan_diagnostics.text[:])
	testing.expect_value(t, nan_error, Error.None)
	testing.expect_value(t, nan_found, 1)
	testing.expect_value(t, nan_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_bools_strings_and_enums :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	base, _ := artifact_integer(artifact, true, 0)
	color, _ := artifact_enum(artifact, fields, base)
	if boolean == 0 || i32 == 0 || string_type == 0 || color == 0 {
		return
	}
	diagnostics: cast_case
	held, _, held_error := check_cast(artifact, boolean, Operand{constant = operator_bool_const(t, artifact, 0, true)}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, held.constant), "true")
	number_diagnostics: cast_case
	_, number_found, number_error := check_cast(artifact, boolean, Operand{constant = operator_const(t, artifact, 0, "1")}, "", {}, cast_description(), scratch, number_diagnostics.messages[:], number_diagnostics.labels[:], number_diagnostics.text[:])
	testing.expect_value(t, number_error, Error.None)
	testing.expect_value(t, number_found, 1)
	testing.expect_value(t, number_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, number_diagnostics.messages[0].message, "Cannot cast '1' as 'bool' from 'untyped integer'")
	runtime_truth, _, runtime_error := check_cast(artifact, boolean, Operand{type = i32}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, runtime_error, Error.None)
	testing.expect_value(t, runtime_truth.type, boolean)
	word, _, word_error := check_cast(artifact, string_type, Operand{constant = operator_string_const(t, artifact, 0, "hi")}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, word.constant), "hi")
	u8 := operator_int(t, artifact, false, 8)
	bytes, _ := artifact_slice(artifact, u8)
	view, _, view_error := check_cast(artifact, string_type, Operand{type = bytes}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, view_error, Error.None)
	testing.expect_value(t, view.type, string_type)
	back_diagnostics: cast_case
	_, back_found, back_error := check_cast(artifact, bytes, Operand{type = string_type}, "", {}, cast_description(), scratch, back_diagnostics.messages[:], back_diagnostics.labels[:], back_diagnostics.text[:])
	testing.expect_value(t, back_error, Error.None)
	testing.expect_value(t, back_found, 1)
	testing.expect_value(t, back_diagnostics.messages[0].code, "SEM013")
	variant, _, variant_error := check_cast(artifact, color, Operand{constant = operator_const(t, artifact, 0, "5")}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, variant_error, Error.None)
	testing.expect_value(t, variant.type, color)
	testing.expect_value(t, operator_text(t, artifact, variant.constant), "5")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_cstring_string_pair :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	string_type := operator_string(t, artifact)
	cstring_type, cstring_error := artifact_type(artifact, .CString)
	if string_type == 0 {
		return
	}
	if !testing.expect_value(t, cstring_error, Error.None) || cstring_type == 0 {
		return
	}
	diagnostics: cast_case
	// A `cstring` value converts toward `string` answering the goal.
	view, _, view_error := check_cast(artifact, string_type, Operand{type = cstring_type}, "s", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, view_error, Error.None)
	testing.expect_value(t, view.type, string_type)
	// A `string` value toward `cstring` fails in the cannot shape.
	back_diagnostics: cast_case
	_, back_found, back_error := check_cast(artifact, cstring_type, Operand{type = string_type}, "x", {}, cast_description(), scratch, back_diagnostics.messages[:], back_diagnostics.labels[:], back_diagnostics.text[:])
	testing.expect_value(t, back_error, Error.None)
	testing.expect_value(t, back_found, 1)
	testing.expect_value(t, back_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, back_diagnostics.messages[0].message, "Cannot cast 'x' as 'cstring' from 'string'")
	// An untyped string constant toward `cstring` converts cleanly.
	plain_diagnostics: cast_case
	plain, _, plain_error := check_cast(artifact, cstring_type, Operand{constant = operator_string_const(t, artifact, 0, "hi")}, `"hi"`, {}, cast_description(), scratch, plain_diagnostics.messages[:], plain_diagnostics.labels[:], plain_diagnostics.text[:])
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain.type, cstring_type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_any_source :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	any_type, _ := artifact_type(artifact, .Any)
	span := source.Span{1, 54, 55}
	if int_type == 0 || any_type == 0 {
		return
	}
	// `any` sources fail head-only naming the source `any`.
	miss_diagnostics: cast_case
	_, miss_found, miss_error := check_cast(artifact, int_type, Operand{type = any_type}, "a", span, cast_description(), scratch, miss_diagnostics.messages[:], miss_diagnostics.labels[:], miss_diagnostics.text[:])
	testing.expect_value(t, miss_error, Error.None)
	testing.expect_value(t, miss_found, 1)
	testing.expect_value(t, miss_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, miss_diagnostics.messages[0].message, "Cannot cast 'a' as 'int' from 'any'")
	testing.expect_value(t, miss_diagnostics.messages[0].primary.start, u64(54))
	testing.expect_value(t, miss_diagnostics.messages[0].primary.end, u64(55))
	// Identity toward `any` concludes cleanly through the same-type rule.
	plain_diagnostics: cast_case
	plain, _, plain_error := check_cast(artifact, any_type, Operand{type = any_type}, "a", span, cast_description(), scratch, plain_diagnostics.messages[:], plain_diagnostics.labels[:], plain_diagnostics.text[:])
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain.type, any_type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_any_goal_accepts :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	any_type, _ := artifact_type(artifact, .Any)
	span := source.Span{1, 54, 55}
	if int_type == 0 || any_type == 0 {
		return
	}
	// Typed values conclude into `any` without folding.
	typed_diagnostics: cast_case
	typed, _, typed_error := check_cast(artifact, any_type, Operand{type = int_type}, "n", span, cast_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed.type, any_type)
	testing.expect_value(t, typed.constant, Constant_ID(0))
	// Untyped constants conclude the same way, keeping no
	// constant behind.
	whole := operator_const(t, artifact, 0, "1")
	untyped_diagnostics: cast_case
	untyped, untyped_found, untyped_error := check_cast(artifact, any_type, Operand{constant = whole}, "1", span, cast_description(), scratch, untyped_diagnostics.messages[:], untyped_diagnostics.labels[:], untyped_diagnostics.text[:])
	testing.expect_value(t, untyped_error, Error.None)
	testing.expect_value(t, untyped_found, 0)
	testing.expect_value(t, untyped.type, any_type)
	testing.expect_value(t, untyped.constant, Constant_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
type_info_of_forms :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	// Non-type, non-typeid arguments report at the argument span.
	value_diagnostics: cast_case
	value_found, value_error := check_type_info_expected({1, 57, 58}, value_diagnostics.messages[:], value_diagnostics.labels[:], value_diagnostics.text[:])
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value_found, 1)
	testing.expect_value(t, value_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, value_diagnostics.messages[0].message, "Expected a type or typeid for 'type_info_of'")
	testing.expect_value(t, value_diagnostics.messages[0].primary.start, u64(57))
	testing.expect_value(t, value_diagnostics.messages[0].primary.end, u64(58))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
typeid_of_forms :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	// Arity violations report at the call-end point.
	few_diagnostics: cast_case
	few_found, few_error := check_typeid_of_arity(0, {1, 48, 48}, few_diagnostics.messages[:], few_diagnostics.labels[:], few_diagnostics.text[:])
	testing.expect_value(t, few_error, Error.None)
	testing.expect_value(t, few_found, 1)
	testing.expect_value(t, few_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, few_diagnostics.messages[0].message, "Too few arguments for 'typeid_of', expected 1, got 0")
	testing.expect_value(t, few_diagnostics.messages[0].primary.start, u64(48))
	testing.expect_value(t, few_diagnostics.messages[0].primary.end, u64(48))
	many_diagnostics: cast_case
	many_found, many_error := check_typeid_of_arity(2, {1, 56, 56}, many_diagnostics.messages[:], many_diagnostics.labels[:], many_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, many_diagnostics.messages[0].message, "Too many arguments for 'typeid_of', expected 1, got 2")
	// Non-type arguments report at the argument span.
	value_diagnostics: cast_case
	value_found, value_error := check_typeid_of_expected({1, 54, 55}, value_diagnostics.messages[:], value_diagnostics.labels[:], value_diagnostics.text[:])
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value_found, 1)
	testing.expect_value(t, value_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, value_diagnostics.messages[0].message, "Expected a type for 'typeid_of'")
	testing.expect_value(t, value_diagnostics.messages[0].primary.start, u64(54))
	testing.expect_value(t, value_diagnostics.messages[0].primary.end, u64(55))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
type_query_forms :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	// Arity violations name the builtin and report at the call-end point.
	few_diagnostics: cast_case
	few_found, few_error := check_type_query_arity("size_of", 0, {1, 48, 48}, few_diagnostics.messages[:], few_diagnostics.labels[:], few_diagnostics.text[:])
	testing.expect_value(t, few_error, Error.None)
	testing.expect_value(t, few_found, 1)
	testing.expect_value(t, few_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, few_diagnostics.messages[0].message, "Too few arguments for 'size_of', expected 1, got 0")
	testing.expect_value(t, few_diagnostics.messages[0].primary.start, u64(48))
	testing.expect_value(t, few_diagnostics.messages[0].primary.end, u64(48))
	many_diagnostics: cast_case
	many_found, many_error := check_type_query_arity("align_of", 2, {1, 56, 56}, many_diagnostics.messages[:], many_diagnostics.labels[:], many_diagnostics.text[:])
	testing.expect_value(t, many_error, Error.None)
	testing.expect_value(t, many_found, 1)
	testing.expect_value(t, many_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, many_diagnostics.messages[0].message, "Too many arguments for 'align_of', expected 1, got 2")
	// Non-type, non-value arguments report at the argument span.
	value_diagnostics: cast_case
	value_found, value_error := check_type_query_expected("size_of", {1, 54, 55}, value_diagnostics.messages[:], value_diagnostics.labels[:], value_diagnostics.text[:])
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value_found, 1)
	testing.expect_value(t, value_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, value_diagnostics.messages[0].message, "Expected a type or value for 'size_of'")
	testing.expect_value(t, value_diagnostics.messages[0].primary.start, u64(54))
	testing.expect_value(t, value_diagnostics.messages[0].primary.end, u64(55))
	// Lone `field = value` calls report at the whole call while
	// mixtures report at the mixing argument.
	field_diagnostics: cast_case
	field_found, field_error := check_builtin_field_call({1, 36, 52}, field_diagnostics.messages[:], field_diagnostics.labels[:], field_diagnostics.text[:])
	testing.expect_value(t, field_error, Error.None)
	testing.expect_value(t, field_found, 1)
	testing.expect_value(t, field_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, field_diagnostics.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, field_diagnostics.messages[0].primary.start, u64(36))
	testing.expect_value(t, field_diagnostics.messages[0].primary.end, u64(52))
	mix_diagnostics: cast_case
	mix_found, mix_error := check_builtin_field_mixture({1, 51, 58}, mix_diagnostics.messages[:], mix_diagnostics.labels[:], mix_diagnostics.text[:])
	testing.expect_value(t, mix_error, Error.None)
	testing.expect_value(t, mix_found, 1)
	testing.expect_value(t, mix_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, mix_diagnostics.messages[0].message, "Mixture of 'field = value' and value elements in a builtin call is not allowed")
	testing.expect_value(t, mix_diagnostics.messages[0].primary.start, u64(51))
	testing.expect_value(t, mix_diagnostics.messages[0].primary.end, u64(58))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
builtin_unsupported_forms :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	// Domain mismatches name the builtin and the domain at the
	// call span, suggesting `card` for bit sets.
	plain_diagnostics: cast_case
	plain_found, plain_error := check_builtin_unsupported("len", "int", false, {1, 36, 42}, plain_diagnostics.messages[:], plain_diagnostics.labels[:], plain_diagnostics.text[:])
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain_found, 1)
	testing.expect_value(t, plain_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, plain_diagnostics.messages[0].message, "'len' is not supported for 'int'")
	testing.expect_value(t, plain_diagnostics.messages[0].primary.start, u64(36))
	testing.expect_value(t, plain_diagnostics.messages[0].primary.end, u64(42))
	card_diagnostics: cast_case
	card_found, card_error := check_builtin_unsupported("len", "bit_set[0..=1]", true, {1, 36, 56}, card_diagnostics.messages[:], card_diagnostics.labels[:], card_diagnostics.text[:])
	testing.expect_value(t, card_error, Error.None)
	testing.expect_value(t, card_found, 1)
	testing.expect_value(t, card_diagnostics.messages[0].message, "'len' is not supported for 'bit_set[0..=1]', did you mean 'card'?")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_distinct_base :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	string_type := operator_string(t, artifact)
	made_distinct, _ := artifact_distinct(artifact, string_type)
	if string_type == 0 || made_distinct == 0 {
		return
	}
	// Distinct sources toward their base goal conclude cleanly.
	diagnostics: cast_case
	made, _, made_error := check_cast(artifact, string_type, Operand{type = made_distinct}, "d", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, made.type, string_type)
	// Base sources toward their distinct goal conclude cleanly.
	back_diagnostics: cast_case
	back, _, back_error := check_cast(artifact, made_distinct, Operand{type = string_type}, "s", {}, cast_description(), scratch, back_diagnostics.messages[:], back_diagnostics.labels[:], back_diagnostics.text[:])
	testing.expect_value(t, back_error, Error.None)
	testing.expect_value(t, back.type, made_distinct)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_nil_goals :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, int_type)
	span := source.Span{1, 47, 50}
	if int_type == 0 || pointer == 0 {
		return
	}
	// Nilable goals conclude cleanly answering the goal.
	diagnostics: cast_case
	view, view_found, view_error := check_cast_nil(artifact, pointer, span, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, view_error, Error.None)
	testing.expect_value(t, view_found, 0)
	testing.expect_value(t, view.type, pointer)
	// Other goals fail head-only naming `nil` from `untyped nil`.
	miss_diagnostics: cast_case
	_, miss_found, miss_error := check_cast_nil(artifact, int_type, span, cast_description(), scratch, miss_diagnostics.messages[:], miss_diagnostics.labels[:], miss_diagnostics.text[:])
	testing.expect_value(t, miss_error, Error.None)
	testing.expect_value(t, miss_found, 1)
	testing.expect_value(t, miss_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, miss_diagnostics.messages[0].message, "Cannot cast 'nil' as 'int' from 'untyped nil'")
	testing.expect_value(t, miss_diagnostics.messages[0].primary.start, u64(47))
	testing.expect_value(t, miss_diagnostics.messages[0].primary.end, u64(50))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
casts_pointers_through_uintptr :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node, _, _ := select_struct_fixture(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	int_type := operator_int(t, artifact, true, 0)
	uint_type, _ := artifact_integer(artifact, false, 0)
	uintptr_type, _ := artifact_uintptr(artifact)
	pointer, _ := artifact_pointer(artifact, node)
	other, _ := artifact_pointer(artifact, i32)
	if node == 0 || i32 == 0 || int_type == 0 || uint_type == 0 || uintptr_type == 0 || pointer == 0 || other == 0 {
		return
	}
	// Only nominal `uintptr` converts to and from pointers; the
	// unsigned pointer-sized `uint` stays a distinct spelling and
	// fails with the conversion guidance.
	equal, _ := types_equal(artifact, uint_type, uintptr_type)
	testing.expect(t, !equal)
	diagnostics: cast_case
	address, _, address_error := check_cast(artifact, uintptr_type, Operand{type = pointer}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, address_error, Error.None)
	testing.expect_value(t, address.type, uintptr_type)
	back, _, back_error := check_cast(artifact, pointer, Operand{type = uintptr_type}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, back_error, Error.None)
	testing.expect_value(t, back.type, pointer)
	across, _, across_error := check_cast(artifact, other, Operand{type = pointer}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, across_error, Error.None)
	testing.expect_value(t, across.type, other)
	wide_diagnostics: cast_case
	_, wide_found, wide_error := check_cast(artifact, uint_type, Operand{type = pointer}, "", {}, cast_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Cannot cast value as 'uint' from '^struct {x: f32, y: f32}'")
	testing.expect_value(t, len(wide_diagnostics.messages[0].notes), 1)
	testing.expect_value(t, wide_diagnostics.messages[0].notes[0], "\tSuggestion: for a pointer to be casted to an integer, it must be converted to 'uintptr' first")
	signed_diagnostics: cast_case
	_, signed_found, signed_error := check_cast(artifact, int_type, Operand{type = pointer}, "", {}, cast_description(), scratch, signed_diagnostics.messages[:], signed_diagnostics.labels[:], signed_diagnostics.text[:])
	testing.expect_value(t, signed_error, Error.None)
	testing.expect_value(t, signed_found, 1)
	testing.expect_value(t, signed_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, signed_diagnostics.messages[0].message, "Cannot cast value as 'int' from '^struct {x: f32, y: f32}'")
	testing.expect_value(t, len(signed_diagnostics.messages[0].notes), 1)
	testing.expect_value(t, signed_diagnostics.messages[0].notes[0], "\tSuggestion: for a pointer to be casted to an integer, it must be converted to 'uintptr' first")
	number_diagnostics: cast_case
	_, number_found, number_error := check_cast(artifact, pointer, Operand{type = i32}, "", {}, cast_description(), scratch, number_diagnostics.messages[:], number_diagnostics.labels[:], number_diagnostics.text[:])
	testing.expect_value(t, number_error, Error.None)
	testing.expect_value(t, number_found, 1)
	testing.expect_value(t, number_diagnostics.messages[0].message, "Cannot cast value as '^struct {x: f32, y: f32}' from 'i32'")
	testing.expect_value(t, len(number_diagnostics.messages[0].notes), 1)
	testing.expect_value(t, number_diagnostics.messages[0].notes[0], "\tSuggestion: for an integer to be casted to a pointer, it must be converted to 'uintptr' first")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
conversion_arity_heads_name_goal :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	if u8 == 0 {
		return
	}
	diagnostics: cast_case
	missing_found, missing_error := check_conversion_arity(artifact, u8, .Missing, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing_found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, diagnostics.messages[0].message, "Missing argument in conversion to 'u8'")
	too_diagnostics: cast_case
	too_found, too_error := check_conversion_arity(artifact, u8, .Too_Many, {}, cast_description(), scratch, too_diagnostics.messages[:], too_diagnostics.labels[:], too_diagnostics.text[:])
	testing.expect_value(t, too_error, Error.None)
	testing.expect_value(t, too_found, 1)
	testing.expect_value(t, too_diagnostics.messages[0].message, "Too many arguments in conversion to 'u8'")
	named_diagnostics: cast_case
	named_found, named_error := check_conversion_arity(artifact, u8, .Named_Field, {}, cast_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named_diagnostics.messages[0].message, "'field = value' cannot be used in a type conversion")
	mix_diagnostics: cast_case
	mix_found, mix_error := check_conversion_arity(artifact, u8, .Mixture, {}, cast_description(), scratch, mix_diagnostics.messages[:], mix_diagnostics.labels[:], mix_diagnostics.text[:])
	testing.expect_value(t, mix_error, Error.None)
	testing.expect_value(t, mix_found, 1)
	testing.expect_value(t, mix_diagnostics.messages[0].message, "Mixture of 'field = value' and value elements in a type conversion is not allowed")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
conversion_integer_note_matrix :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	if u8 == 0 {
		return
	}
	diagnostics: cast_case
	_, wide_found, wide_error := check_cast(artifact, u8, Operand{constant = operator_const(t, artifact, 0, "300")}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot cast '300' as 'u8' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\t'300' cannot be represented as the type 'u8'")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\tThe maximum value that can be represented by 'u8' is '255'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
conversion_negative_suggests_below_maximum :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	if u8 == 0 {
		return
	}
	diagnostics: cast_case
	_, small_found, small_error := check_cast(artifact, u8, Operand{constant = operator_const(t, artifact, 0, "-1")}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, small_error, Error.None)
	testing.expect_value(t, small_found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot cast '-1' as 'u8' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 3)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\t'-1' cannot be represented as the type 'u8'")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\tA negative value cannot be represented by the unsigned integer type 'u8'")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\tSuggestion: ~u8(0)")
	quiet_diagnostics: cast_case
	_, quiet_found, quiet_error := check_cast(artifact, u8, Operand{constant = operator_const(t, artifact, 0, "-255")}, "", {}, cast_description(), scratch, quiet_diagnostics.messages[:], quiet_diagnostics.labels[:], quiet_diagnostics.text[:])
	testing.expect_value(t, quiet_error, Error.None)
	testing.expect_value(t, quiet_found, 1)
	testing.expect_value(t, len(quiet_diagnostics.messages[0].notes), 2)
	testing.expect_value(t, quiet_diagnostics.messages[0].notes[1], "\tA negative value cannot be represented by the unsigned integer type 'u8'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
conversion_truncation_forms :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	boolean := operator_bool(t, artifact)
	if u8 == 0 || boolean == 0 {
		return
	}
	diagnostics: cast_case
	half, _ := artifact_constant_rational(artifact, 0, "7/2")
	_, fraction_found, fraction_error := check_cast(artifact, u8, Operand{constant = half}, "", {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot cast '7/2' as 'u8' from 'untyped float'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\t7.0/2 cannot be represented without truncation/rounding as the type 'u8'")
	pair_diagnostics: cast_case
	pair, _ := artifact_constant_rational(artifact, 0, "1500/1")
	_, pair_found, pair_error := check_cast(artifact, u8, Operand{constant = pair}, "", {}, cast_description(), scratch, pair_diagnostics.messages[:], pair_diagnostics.labels[:], pair_diagnostics.text[:])
	testing.expect_value(t, pair_error, Error.None)
	testing.expect_value(t, pair_found, 1)
	testing.expect_value(t, len(pair_diagnostics.messages[0].notes), 2)
	testing.expect_value(t, pair_diagnostics.messages[0].notes[0], "\t1500 cannot be represented without truncation/rounding as the type 'u8'")
	testing.expect_value(t, pair_diagnostics.messages[0].notes[1], "\tThe maximum value that can be represented by 'u8' is '255'")
	bool_diagnostics: cast_case
	_, bool_found, bool_error := check_cast(artifact, boolean, Operand{constant = operator_const(t, artifact, 0, "1")}, "", {}, cast_description(), scratch, bool_diagnostics.messages[:], bool_diagnostics.labels[:], bool_diagnostics.text[:])
	testing.expect_value(t, bool_error, Error.None)
	testing.expect_value(t, bool_found, 1)
	testing.expect_value(t, len(bool_diagnostics.messages[0].notes), 1)
	testing.expect_value(t, bool_diagnostics.messages[0].notes[0], "\t'1' cannot be represented as the type 'bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
transmutes_sizes_without_folding :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	prims := host64_extents()
	i32 := operator_int(t, artifact, true, 32)
	i64, _ := artifact_integer(artifact, true, 64)
	f32, _ := artifact_float(artifact, 32)
	string_type := operator_string(t, artifact)
	u8 := operator_int(t, artifact, false, 8)
	wide, _ := artifact_array(artifact, u8, 16)
	if i32 == 0 || i64 == 0 || f32 == 0 || string_type == 0 || u8 == 0 || wide == 0 {
		return
	}
	bits := Operand{type = i32, constant = operator_const(t, artifact, i32, "12345")}
	diagnostics: cast_case
	reinterpreted, _, reinterpret_error := check_transmute(artifact, f32, bits, "bits", prims, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, reinterpret_error, Error.None)
	testing.expect_value(t, reinterpreted.type, f32)
	testing.expect_value(t, reinterpreted.constant, Constant_ID(0))
	size_diagnostics: cast_case
	_, size_found, size_error := check_transmute(artifact, i64, bits, "bits", prims, {}, cast_description(), scratch, size_diagnostics.messages[:], size_diagnostics.labels[:], size_diagnostics.text[:])
	testing.expect_value(t, size_error, Error.None)
	testing.expect_value(t, size_found, 1)
	testing.expect_value(t, size_diagnostics.messages[0].code, "SEM014")
	testing.expect_value(t, size_diagnostics.messages[0].message, "Cannot transmute 'bits' to 'i64', 4 vs 8 bytes")
	naked_diagnostics: cast_case
	_, naked_found, naked_error := check_transmute(artifact, f32, Operand{constant = operator_const(t, artifact, 0, "1")}, "1", prims, {}, cast_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, "Cannot transmute untyped expression: '1'")
	word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "0123456789abcdef")}
	header, _, header_error := check_transmute(artifact, wide, word, "word", prims, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, header_error, Error.None)
	testing.expect_value(t, header.type, wide)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
transmutes_new_kind_sizes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	prims := host64_extents()
	any_type, any_error := artifact_type(artifact, .Any)
	cstring_type, cstring_error := artifact_type(artifact, .CString)
	typeid_type, typeid_error := artifact_type(artifact, .Typeid)
	i64, _ := artifact_integer(artifact, true, 64)
	i128, _ := artifact_integer(artifact, true, 128)
	i16, _ := artifact_integer(artifact, true, 16)
	if !testing.expect_value(t, any_error, Error.None) || any_type == 0 {
		return
	}
	if !testing.expect_value(t, cstring_error, Error.None) || cstring_type == 0 {
		return
	}
	if !testing.expect_value(t, typeid_error, Error.None) || typeid_type == 0 {
		return
	}
	if i64 == 0 || i128 == 0 || i16 == 0 {
		return
	}
	// `any` transmutes at sixteen bytes against a sixteen-byte goal.
	whole := Operand{type = i128}
	any_diagnostics: cast_case
	any_result, _, any_result_error := check_transmute(artifact, any_type, whole, "whole", prims, {}, cast_description(), scratch, any_diagnostics.messages[:], any_diagnostics.labels[:], any_diagnostics.text[:])
	testing.expect_value(t, any_result_error, Error.None)
	testing.expect_value(t, any_result.type, any_type)
	// `any` against `i64` fails in the reference spelling shape.
	small_diagnostics: cast_case
	_, small_found, small_error := check_transmute(artifact, i64, Operand{type = any_type}, "v", prims, {}, cast_description(), scratch, small_diagnostics.messages[:], small_diagnostics.labels[:], small_diagnostics.text[:])
	testing.expect_value(t, small_error, Error.None)
	testing.expect_value(t, small_found, 1)
	testing.expect_value(t, small_diagnostics.messages[0].code, "SEM014")
	testing.expect_value(t, small_diagnostics.messages[0].message, "Cannot transmute 'v' to 'i64', 16 vs 8 bytes")
	// `cstring` and `typeid` transmute cleanly at eight bytes.
	narrow := Operand{type = i64}
	cstring_diagnostics: cast_case
	cstring_result, _, cstring_result_error := check_transmute(artifact, cstring_type, narrow, "narrow", prims, {}, cast_description(), scratch, cstring_diagnostics.messages[:], cstring_diagnostics.labels[:], cstring_diagnostics.text[:])
	testing.expect_value(t, cstring_result_error, Error.None)
	testing.expect_value(t, cstring_result.type, cstring_type)
	typeid_diagnostics: cast_case
	typeid_result, _, typeid_result_error := check_transmute(artifact, typeid_type, narrow, "narrow", prims, {}, cast_description(), scratch, typeid_diagnostics.messages[:], typeid_diagnostics.labels[:], typeid_diagnostics.text[:])
	testing.expect_value(t, typeid_result_error, Error.None)
	testing.expect_value(t, typeid_result.type, typeid_type)
	// `cstring` against `i16` fails naming both byte counts.
	tiny_diagnostics: cast_case
	_, tiny_found, tiny_error := check_transmute(artifact, i16, Operand{type = cstring_type}, "s", prims, {}, cast_description(), scratch, tiny_diagnostics.messages[:], tiny_diagnostics.labels[:], tiny_diagnostics.text[:])
	testing.expect_value(t, tiny_error, Error.None)
	testing.expect_value(t, tiny_found, 1)
	testing.expect_value(t, tiny_diagnostics.messages[0].message, "Cannot transmute 's' to 'i16', 8 vs 2 bytes")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
