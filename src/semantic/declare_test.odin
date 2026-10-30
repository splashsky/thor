package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:testing"

@(private="package")
declare_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
declare_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

@(private="package")
declare_value :: proc(t: ^testing.T, artifact: Artifact, text: string) -> Declare_Value {
	return Declare_Value{value = Operand{constant = operator_const(t, artifact, 0, text)}, spelling = text, folded = text}
}

@(private="package")
declare_target :: proc(name: string, type: Type_ID, mutable: bool) -> Assign_Target {
	return Assign_Target{name = name, type = type, mutable = mutable}
}

@(test)
declares_accept_any_goals :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	any_type, _ := artifact_type(artifact, .Any)
	int_type := operator_int(t, artifact, true, 0)
	if any_type == 0 || int_type == 0 {
		return
	}
	// Untyped constants conclude into `any` without folding;
	// typed values conclude by identity.
	names := [?]Declare_Name{{name = "x"}}
	whole := [?]Declare_Value{declare_value(t, artifact, "1")}
	whole_types := [?]Type_ID{0}
	whole_diagnostics: declare_case
	whole_found, whole_error := check_declare(artifact, names[:], any_type, "any", whole[:], false, false, {}, declare_description(), scratch, whole_diagnostics.messages[:], whole_diagnostics.labels[:], whole_diagnostics.text[:], whole_types[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, whole_found, 0)
	testing.expect_value(t, whole_types[0], any_type)
	typed := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "n", folded = "n"}}
	typed_types := [?]Type_ID{0}
	typed_diagnostics: declare_case
	typed_found, typed_error := check_declare(artifact, names[:], any_type, "any", typed[:], false, false, {}, declare_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:], typed_types[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 0)
	testing.expect_value(t, typed_types[0], any_type)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_match_counts :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	int_type := operator_int(t, artifact, true, 0)
	if i32 == 0 || int_type == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}, {name = "y"}}
	values := [?]Declare_Value{declare_value(t, artifact, "1"), declare_value(t, artifact, "2")}
	types := [?]Type_ID{0, 0}
	found, check_error := check_declare(artifact, names[:], 0, "", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	first_equal, _ := types_equal(artifact, types[0], int_type)
	testing.expect_value(t, first_equal, true)
	second_equal, _ := types_equal(artifact, types[1], int_type)
	testing.expect_value(t, second_equal, true)
	short_diagnostics: declare_case
	short_types := [?]Type_ID{0, 0}
	short_found, short_error := check_declare(artifact, names[:], 0, "", values[:1], false, false, {}, declare_description(), scratch, short_diagnostics.messages[:], short_diagnostics.labels[:], short_diagnostics.text[:], short_types[:])
	testing.expect_value(t, short_error, Error.None)
	testing.expect_value(t, short_found, 1)
	testing.expect_value(t, short_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, short_diagnostics.messages[0].message, "Assignment count mismatch '2' = '1'")
	short_equal, _ := types_equal(artifact, short_types[0], int_type)
	testing.expect_value(t, short_equal, true)
	testing.expect_value(t, short_types[1], Type_ID(0))
	expanded_diagnostics: declare_case
	long_names := [?]Declare_Name{{name = "x"}, {name = "y"}, {name = "z"}}
	expanded_types := [?]Type_ID{0, 0, 0}
	expanded_found, expanded_error := check_declare(artifact, long_names[:], 0, "", values[:], true, false, {}, declare_description(), scratch, expanded_diagnostics.messages[:], expanded_diagnostics.labels[:], expanded_diagnostics.text[:], expanded_types[:])
	testing.expect_value(t, expanded_error, Error.None)
	testing.expect_value(t, expanded_found, 2)
	testing.expect_value(t, expanded_diagnostics.messages[0].message, "Assignment count mismatch '3' = '2'")
	testing.expect_value(t, expanded_diagnostics.messages[1].message, "Missing expression for 'z'")
	testing.expect_value(t, expanded_types[2], Type_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_bool_to_integer_legacy :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	flag := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], i32, "i32", flag[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_infer_defaults :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	if int_type == 0 || i32 == 0 || f64 == 0 || boolean == 0 || string_type == 0 {
		return
	}
	diagnostics: declare_case
	whole := [?]Declare_Name{{name = "x"}}
	whole_values := [?]Declare_Value{declare_value(t, artifact, "1")}
	whole_types := [?]Type_ID{0}
	whole_found, whole_error := check_declare(artifact, whole[:], 0, "", whole_values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], whole_types[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, whole_found, 0)
	whole_equal, _ := types_equal(artifact, whole_types[0], int_type)
	testing.expect_value(t, whole_equal, true)
	three_halves, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction_values := [?]Declare_Value{{value = Operand{constant = three_halves}}}
	fraction_types := [?]Type_ID{0}
	fraction_diagnostics: declare_case
	fraction_found, fraction_error := check_declare(artifact, whole[:], 0, "", fraction_values[:], false, false, {}, declare_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:], fraction_types[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 0)
	fraction_equal, _ := types_equal(artifact, fraction_types[0], f64)
	testing.expect_value(t, fraction_equal, true)
	truth_values := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}}}
	truth_types := [?]Type_ID{0}
	truth_diagnostics: declare_case
	truth_found, truth_error := check_declare(artifact, whole[:], 0, "", truth_values[:], false, false, {}, declare_description(), scratch, truth_diagnostics.messages[:], truth_diagnostics.labels[:], truth_diagnostics.text[:], truth_types[:])
	testing.expect_value(t, truth_error, Error.None)
	testing.expect_value(t, truth_found, 0)
	truth_equal, _ := types_equal(artifact, truth_types[0], boolean)
	testing.expect_value(t, truth_equal, true)
	word_values := [?]Declare_Value{{value = Operand{constant = operator_string_const(t, artifact, 0, "hi")}}}
	word_types := [?]Type_ID{0}
	word_diagnostics: declare_case
	word_found, word_error := check_declare(artifact, whole[:], 0, "", word_values[:], false, false, {}, declare_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:], word_types[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 0)
	word_equal, _ := types_equal(artifact, word_types[0], string_type)
	testing.expect_value(t, word_equal, true)
	typed_values := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}}}
	typed_types := [?]Type_ID{0}
	typed_diagnostics: declare_case
	typed_found, typed_error := check_declare(artifact, whole[:], 0, "", typed_values[:], false, false, {}, declare_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:], typed_types[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 0)
	typed_equal, _ := types_equal(artifact, typed_types[0], i32)
	testing.expect_value(t, typed_equal, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_check_typed_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	u8 := operator_int(t, artifact, false, 8)
	f64, _ := artifact_float(artifact, 64)
	if i32 == 0 || u8 == 0 || f64 == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	wide := [?]Declare_Value{declare_value(t, artifact, "300")}
	wide_types := [?]Type_ID{0}
	wide_found, wide_error := check_declare(artifact, names[:], u8, "", wide[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], wide_types[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	fraction_diagnostics: declare_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction := [?]Declare_Value{{value = Operand{constant = half}, spelling = "1.5"}}
	fraction_types := [?]Type_ID{0}
	fraction_found, fraction_error := check_declare(artifact, names[:], i32, "", fraction[:], false, false, {}, declare_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:], fraction_types[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, fraction_diagnostics.messages[0].message, "'1.5' truncated to 'i32', got 3.0/2")
	typed_diagnostics: declare_case
	five := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}, spelling = "5"}}
	typed_types := [?]Type_ID{0}
	typed_found, typed_error := check_declare(artifact, names[:], f64, "", five[:], false, false, {}, declare_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:], typed_types[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in a variable declaration")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_negative_unsigned_suggests :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	if u8 == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	one := [?]Declare_Value{declare_value(t, artifact, "-1")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], u8, "", one[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '-1' from '-1' to 'u8' from 'untyped integer'")
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tA negative value cannot be represented by the unsigned integer type 'u8'")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\tSuggestion: ~u8(0)")
	quiet_diagnostics: declare_case
	many := [?]Declare_Value{declare_value(t, artifact, "-300")}
	quiet_types := [?]Type_ID{0}
	quiet_found, quiet_error := check_declare(artifact, names[:], u8, "", many[:], false, false, {}, declare_description(), scratch, quiet_diagnostics.messages[:], quiet_diagnostics.labels[:], quiet_diagnostics.text[:], quiet_types[:])
	testing.expect_value(t, quiet_error, Error.None)
	testing.expect_value(t, quiet_found, 1)
	testing.expect_value(t, quiet_diagnostics.messages[0].message, "Cannot convert numeric value '-300' from '-300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, quiet_diagnostics.messages[0].notes[0], "\tA negative value cannot be represented by the unsigned integer type 'u8'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_suppress_expansion_siblings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	if i32 == 0 || f64 == 0 {
		return
	}
	shared := source.Span{start = 1, end = 2}
	five := operator_const(t, artifact, i32, "5")
	six := operator_const(t, artifact, i32, "6")
	names := [?]Declare_Name{{name = "x"}, {name = "y"}}
	values := [?]Declare_Value{
		{span = shared, value = Operand{type = i32, constant = five}, spelling = "5"},
		{span = shared, value = Operand{type = i32, constant = six}, spelling = "6"},
	}
	types := [?]Type_ID{0, 0}
	diagnostics: declare_case
	found, check_error := check_declare(artifact, names[:], f64, "", values[:], true, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in a variable declaration")
	split_diagnostics: declare_case
	split := [?]Declare_Value{
		{span = shared, value = Operand{type = i32, constant = five}, spelling = "5"},
		{span = source.Span{start = 3, end = 4}, value = Operand{type = i32, constant = six}, spelling = "6"},
	}
	split_types := [?]Type_ID{0, 0}
	split_found, split_error := check_declare(artifact, names[:], f64, "", split[:], true, false, {}, declare_description(), scratch, split_diagnostics.messages[:], split_diagnostics.labels[:], split_diagnostics.text[:], split_types[:])
	testing.expect_value(t, split_error, Error.None)
	testing.expect_value(t, split_found, 2)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_suppress_expansion_siblings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	if i32 == 0 || f64 == 0 {
		return
	}
	shared := source.Span{start = 1, end = 2}
	five := operator_const(t, artifact, i32, "5")
	six := operator_const(t, artifact, i32, "6")
	targets := [?]Assign_Target{declare_target("x", f64, true), declare_target("y", f64, true)}
	values := [?]Declare_Value{
		{span = shared, value = Operand{type = i32, constant = five}, spelling = "5"},
		{span = shared, value = Operand{type = i32, constant = six}, spelling = "6"},
	}
	diagnostics: declare_case
	found, check_error := check_assign(artifact, targets[:], values[:], true, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in assignment")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_enum_mismatches :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	color := operator_enum(t, artifact, "0", "2")
	string_type := operator_string(t, artifact)
	if color == 0 || string_type == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "hue"}}
	raw := [?]Declare_Value{{value = Operand{constant = operator_const(t, artifact, 0, "5")}, spelling = "5", folded = "5"}}
	raw_types := [?]Type_ID{0}
	raw_found, raw_error := check_declare(artifact, names[:], color, "E", raw[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], raw_types[:])
	testing.expect_value(t, raw_error, Error.None)
	testing.expect_value(t, raw_found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '5' to 'E' from 'untyped integer'")
	named_diagnostics: declare_case
	named := [?]Declare_Value{{value = Operand{constant = operator_const(t, artifact, 0, "5")}, spelling = "C", folded = "5"}}
	named_types := [?]Type_ID{0}
	named_found, named_error := check_declare(artifact, names[:], color, "E", named[:], false, false, {}, declare_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:], named_types[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 1)
	testing.expect_value(t, named_diagnostics.messages[0].message, "Cannot convert untyped value 'C' to 'E' from 'untyped integer'")
	word_diagnostics: declare_case
	word_names := [?]Declare_Name{{name = "label"}}
	flag := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	flag_types := [?]Type_ID{0}
	flag_found, flag_error := check_declare(artifact, word_names[:], string_type, "string", flag[:], false, false, {}, declare_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:], flag_types[:])
	testing.expect_value(t, flag_error, Error.None)
	testing.expect_value(t, flag_found, 1)
	testing.expect_value(t, word_diagnostics.messages[0].message, "Cannot convert 'true' to 'string' from 'untyped bool', got true")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_whole_floats :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "z"}}
	four, _ := artifact_constant_rational(artifact, 0, "4/2")
	half := [?]Declare_Value{{value = Operand{constant = four}, spelling = "4.0/2", folded = "4/2"}}
	half_types := [?]Type_ID{0}
	half_found, half_error := check_declare(artifact, names[:], int_type, "int", half[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], half_types[:])
	testing.expect_value(t, half_error, Error.None)
	testing.expect_value(t, half_found, 0)
	pair_diagnostics: declare_case
	two, _ := artifact_constant_rational(artifact, 0, "20/10")
	entire := [?]Declare_Value{{value = Operand{constant = two}, spelling = "2.0", folded = "20/10"}}
	entire_types := [?]Type_ID{0}
	entire_found, entire_error := check_declare(artifact, names[:], int_type, "int", entire[:], false, false, {}, declare_description(), scratch, pair_diagnostics.messages[:], pair_diagnostics.labels[:], pair_diagnostics.text[:], entire_types[:])
	testing.expect_value(t, entire_error, Error.None)
	testing.expect_value(t, entire_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_zero_initialize :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}, {name = "y"}}
	types := [?]Type_ID{0, 0}
	found, check_error := check_declare(artifact, names[:], i32, "", nil, false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], i32)
	testing.expect_value(t, types[1], i32)
	bare_diagnostics: declare_case
	single := [?]Declare_Name{{name = "x"}}
	single_types := [?]Type_ID{0}
	bare_found, bare_error := check_declare(artifact, single[:], 0, "", nil, false, false, {}, declare_description(), scratch, bare_diagnostics.messages[:], bare_diagnostics.labels[:], bare_diagnostics.text[:], single_types[:])
	testing.expect_value(t, bare_error, Error.None)
	testing.expect_value(t, bare_found, 1)
	testing.expect_value(t, bare_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, bare_diagnostics.messages[0].message, "Assignment count mismatch '1' = '0'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_require_constants :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "X"}}
	flowing := [?]Declare_Value{{value = Operand{type = i32}, spelling = "f"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], 0, "", flowing[:], false, true, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "'f' is not a compile-time known constant")
	testing.expect_value(t, types[0], Type_ID(0))
	held_diagnostics: declare_case
	held := [?]Declare_Value{declare_value(t, artifact, "7")}
	held_types := [?]Type_ID{0}
	held_found, held_error := check_declare(artifact, names[:], 0, "", held[:], false, true, {}, declare_description(), scratch, held_diagnostics.messages[:], held_diagnostics.labels[:], held_diagnostics.text[:], held_types[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, held_found, 0)
	held_equal, _ := types_equal(artifact, held_types[0], operator_int(t, artifact, true, 0))
	testing.expect_value(t, held_equal, true)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_name_nominal_goals :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	members, scope_error := artifact_scope(artifact, root, .Block)
	if !testing.expect_value(t, scope_error, Error.None) || members == 0 {
		return
	}
	made, made_error := artifact_struct(artifact, members)
	if !testing.expect_value(t, made_error, Error.None) || made == 0 {
		return
	}
	named, named_error := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	if !testing.expect_value(t, named_error, Error.None) || named == 0 {
		return
	}
	// Bare targets render the definition instead of the fallback.
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("x", made, true)}
	values := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_reject_immutable :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("x", i32, false)}
	values := [?]Declare_Value{declare_value(t, artifact, "2")}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign to 'x'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_convert_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	f64, _ := artifact_float(artifact, 64)
	if int_type == 0 || f64 == 0 {
		return
	}
	diagnostics: declare_case
	wide := [?]Assign_Target{declare_target("y", f64, true)}
	one := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, wide[:], one[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	narrow_diagnostics: declare_case
	narrow := [?]Assign_Target{declare_target("x", int_type, true)}
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction := [?]Declare_Value{{value = Operand{constant = half}, spelling = "1.5"}}
	fraction_found, fraction_error := check_assign(artifact, narrow[:], fraction[:], false, .None, {}, {}, declare_description(), scratch, narrow_diagnostics.messages[:], narrow_diagnostics.labels[:], narrow_diagnostics.text[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, narrow_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, narrow_diagnostics.messages[0].message, "'1.5' truncated to 'int', got 3.0/2")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_compound_arithmetic :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	if int_type == 0 || boolean == 0 || string_type == 0 {
		return
	}
	diagnostics: declare_case
	counter := [?]Assign_Target{declare_target("c", int_type, true)}
	two := [?]Declare_Value{declare_value(t, artifact, "2")}
	found, check_error := check_assign(artifact, counter[:], two[:], false, .Add, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	word_diagnostics: declare_case
	word := [?]Declare_Value{{value = Operand{constant = operator_string_const(t, artifact, 0, "s")}, spelling = "\"s\"", folded = "\"s\""}}
	word_found, word_error := check_assign(artifact, counter[:], word[:], false, .Add, {}, {}, declare_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 1)
	testing.expect_value(t, word_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, word_diagnostics.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	flag_diagnostics: declare_case
	flag := [?]Assign_Target{declare_target("b", boolean, true)}
	yes := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}}}
	flag_found, flag_error := check_assign(artifact, flag[:], yes[:], false, .Add, {}, {}, declare_description(), scratch, flag_diagnostics.messages[:], flag_diagnostics.labels[:], flag_diagnostics.text[:])
	testing.expect_value(t, flag_error, Error.None)
	testing.expect_value(t, flag_found, 1)
	testing.expect_value(t, flag_diagnostics.messages[0].message, "Operator '+=' is only allowed with numeric expressions")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_compound_matrices :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	square, _ := artifact_matrix(artifact, f32, 2, 2)
	wide, _ := artifact_matrix(artifact, f32, 2, 3)
	if f32 == 0 || square == 0 || wide == 0 {
		return
	}
	diagnostics: declare_case
	target := [?]Assign_Target{declare_target("a", square, true)}
	other := [?]Declare_Value{{value = Operand{type = square}, spelling = "b"}}
	found, check_error := check_assign(artifact, target[:], other[:], false, .Add, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	mismatch_diagnostics: declare_case
	skew := [?]Declare_Value{{value = Operand{type = wide}, spelling = "b"}}
	mismatch_found, mismatch_error := check_assign(artifact, target[:], skew[:], false, .Add, {}, {}, declare_description(), scratch, mismatch_diagnostics.messages[:], mismatch_diagnostics.labels[:], mismatch_diagnostics.text[:])
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_found, 1)
	testing.expect_value(t, mismatch_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Mismatched types in binary matrix expression 'a' for operator '+=' : 'matrix[2, 2]f32' vs 'matrix[2, 3]f32'")
	div_diagnostics: declare_case
	div_found, div_error := check_assign(artifact, target[:], other[:], false, .Quo, {}, {}, declare_description(), scratch, div_diagnostics.messages[:], div_diagnostics.labels[:], div_diagnostics.text[:])
	testing.expect_value(t, div_error, Error.None)
	testing.expect_value(t, div_found, 1)
	testing.expect_value(t, div_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, div_diagnostics.messages[0].message, "Operator '/=' is not allowed with matrix types")
	scalar_diagnostics: declare_case
	one := [?]Declare_Value{declare_value(t, artifact, "1")}
	scalar_found, scalar_error := check_assign(artifact, target[:], one[:], false, .Add, {}, {}, declare_description(), scratch, scalar_diagnostics.messages[:], scalar_diagnostics.labels[:], scalar_diagnostics.text[:])
	testing.expect_value(t, scalar_error, Error.None)
	testing.expect_value(t, scalar_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_compound_needs_single_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: declare_case
	pair := [?]Assign_Target{declare_target("a", int_type, true), declare_target("b", int_type, true)}
	two := [?]Declare_Value{declare_value(t, artifact, "3"), declare_value(t, artifact, "4")}
	found, check_error := check_assign(artifact, pair[:], two[:], false, .Add, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Assignment operator '+=' requires single-valued operands")
	wide_diagnostics: declare_case
	single := [?]Assign_Target{declare_target("a", int_type, true)}
	wide_found, wide_error := check_assign(artifact, single[:], two[:], false, .Add, {}, {}, declare_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Assignment operator '+=' requires single-valued operands")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_compound_any_shapes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	any_type, _ := artifact_type(artifact, .Any)
	int_type := operator_int(t, artifact, true, 0)
	if any_type == 0 || int_type == 0 {
		return
	}
	// Untyped values convert strictly toward `any`.
	target := [?]Assign_Target{declare_target("x", any_type, true)}
	whole := [?]Declare_Value{declare_value(t, artifact, "1")}
	whole_diagnostics: declare_case
	whole_found, whole_error := check_assign(artifact, target[:], whole[:], false, .Add, {}, {}, declare_description(), scratch, whole_diagnostics.messages[:], whole_diagnostics.labels[:], whole_diagnostics.text[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, whole_found, 1)
	testing.expect_value(t, whole_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, whole_diagnostics.messages[0].message, "Cannot convert '1' to 'any' from 'untyped integer', got 1")
	// Nil and typed outsiders take the binary mismatch shape at
	// the operator point.
	nothing := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	nothing_diagnostics: declare_case
	nothing_found, nothing_error := check_assign(artifact, target[:], nothing[:], false, .Add, {1, 40, 42}, {}, declare_description(), scratch, nothing_diagnostics.messages[:], nothing_diagnostics.labels[:], nothing_diagnostics.text[:])
	testing.expect_value(t, nothing_error, Error.None)
	testing.expect_value(t, nothing_found, 1)
	testing.expect_value(t, nothing_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, nothing_diagnostics.messages[0].message, "Mismatched types in binary expression 'x += nil' : 'any' vs 'untyped nil'")
	testing.expect_value(t, nothing_diagnostics.messages[0].primary.start, u64(40))
	testing.expect_value(t, nothing_diagnostics.messages[0].primary.end, u64(40))
	typed := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "n", folded = "n"}}
	typed_diagnostics: declare_case
	typed_found, typed_error := check_assign(artifact, target[:], typed[:], false, .Add, {1, 40, 42}, {}, declare_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Mismatched types in binary expression 'x += n' : 'any' vs 'int'")
	// `any` values fall through to the numeric domain error.
	both := [?]Declare_Value{{value = Operand{type = any_type}, spelling = "y", folded = "y"}}
	both_diagnostics: declare_case
	both_found, both_error := check_assign(artifact, target[:], both[:], false, .Add, {1, 40, 42}, {}, declare_description(), scratch, both_diagnostics.messages[:], both_diagnostics.labels[:], both_diagnostics.text[:])
	testing.expect_value(t, both_error, Error.None)
	testing.expect_value(t, both_found, 1)
	testing.expect_value(t, both_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, both_diagnostics.messages[0].message, "Operator '+=' is only allowed with numeric expressions")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_compound_bitwise :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	f64, _ := artifact_float(artifact, 64)
	if int_type == 0 || boolean == 0 || f64 == 0 {
		return
	}
	diagnostics: declare_case
	mask := [?]Assign_Target{declare_target("i", int_type, true)}
	one := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, mask[:], one[:], false, .Bit_And, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	flag_diagnostics: declare_case
	flag := [?]Assign_Target{declare_target("b", boolean, true)}
	no := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, false)}}}
	flag_found, flag_error := check_assign(artifact, flag[:], no[:], false, .Bit_And, {}, {}, declare_description(), scratch, flag_diagnostics.messages[:], flag_diagnostics.labels[:], flag_diagnostics.text[:])
	testing.expect_value(t, flag_error, Error.None)
	testing.expect_value(t, flag_found, 0)
	float_diagnostics: declare_case
	float := [?]Assign_Target{declare_target("f", f64, true)}
	float_found, float_error := check_assign(artifact, float[:], one[:], false, .Bit_And, {}, {}, declare_description(), scratch, float_diagnostics.messages[:], float_diagnostics.labels[:], float_diagnostics.text[:])
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, float_diagnostics.messages[0].message, "Operator '&=' is only allowed with integers, booleans, or bit sets")
	rem_diagnostics: declare_case
	rem_found, rem_error := check_assign(artifact, float[:], one[:], false, .Rem, {}, {}, declare_description(), scratch, rem_diagnostics.messages[:], rem_diagnostics.labels[:], rem_diagnostics.text[:])
	testing.expect_value(t, rem_error, Error.None)
	testing.expect_value(t, rem_found, 1)
	testing.expect_value(t, rem_diagnostics.messages[0].message, "Operator '%=' is only allowed with integers")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_compound_shifts :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	if int_type == 0 || string_type == 0 {
		return
	}
	diagnostics: declare_case
	counter := [?]Assign_Target{declare_target("i", int_type, true)}
	one := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, counter[:], one[:], false, .Shl, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	range_diagnostics: declare_case
	huge := [?]Declare_Value{declare_value(t, artifact, "2000")}
	range_found, range_error := check_assign(artifact, counter[:], huge[:], false, .Shl, {}, {}, declare_description(), scratch, range_diagnostics.messages[:], range_diagnostics.labels[:], range_diagnostics.text[:])
	testing.expect_value(t, range_error, Error.None)
	testing.expect_value(t, range_found, 1)
	testing.expect_value(t, range_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, range_diagnostics.messages[0].message, "Shift amount '2000' must be <= 1024")
	word_diagnostics: declare_case
	word := [?]Assign_Target{declare_target("s", string_type, true)}
	word_found, word_error := check_assign(artifact, word[:], one[:], false, .Shl, {}, {}, declare_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 1)
	testing.expect_value(t, word_diagnostics.messages[0].message, "Shifted operand 's' must be an integer")
	float_diagnostics: declare_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction := [?]Declare_Value{{value = Operand{constant = half}, spelling = "1.5", folded = "3.0/2"}}
	float_found, float_error := check_assign(artifact, counter[:], fraction[:], false, .Shl, {}, {}, declare_description(), scratch, float_diagnostics.messages[:], float_diagnostics.labels[:], float_diagnostics.text[:])
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].message, "'1.5' truncated to 'uint', got 3.0/2")
	whole_diagnostics: declare_case
	pair, _ := artifact_constant_rational(artifact, 0, "20/10")
	two := [?]Declare_Value{{value = Operand{constant = pair}, spelling = "2.0", folded = "20/10"}}
	whole_found, whole_error := check_assign(artifact, counter[:], two[:], false, .Shl, {}, {}, declare_description(), scratch, whole_diagnostics.messages[:], whole_diagnostics.labels[:], whole_diagnostics.text[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, whole_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_compound_strings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	string_type := operator_string(t, artifact)
	if string_type == 0 {
		return
	}
	diagnostics: declare_case
	word := [?]Assign_Target{declare_target("s", string_type, true)}
	bee := [?]Declare_Value{{value = Operand{constant = operator_string_const(t, artifact, 0, "b")}}}
	found, check_error := check_assign(artifact, word[:], bee[:], false, .Add, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_tailor_assign_tails :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	f64, _ := artifact_float(artifact, 64)
	if i32 == 0 || f64 == 0 {
		return
	}
	names := [?]Declare_Name{{name = "x"}}
	five := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}, spelling = "5"}}
	types := [?]Type_ID{0}
	diagnostics: declare_case
	found, check_error := check_declare(artifact, names[:], f64, "", five[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in a variable declaration")
	target_diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("y", f64, true)}
	target_found, target_error := check_assign(artifact, targets[:], five[:], false, .None, {}, {}, declare_description(), scratch, target_diagnostics.messages[:], target_diagnostics.labels[:], target_diagnostics.text[:])
	testing.expect_value(t, target_error, Error.None)
	testing.expect_value(t, target_found, 1)
	testing.expect_value(t, target_diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in assignment")
	const_diagnostics: declare_case
	const_types := [?]Type_ID{0}
	const_found, const_error := check_declare(artifact, names[:], f64, "", five[:], false, true, {}, declare_description(), scratch, const_diagnostics.messages[:], const_diagnostics.labels[:], const_diagnostics.text[:], const_types[:])
	testing.expect_value(t, const_error, Error.None)
	testing.expect_value(t, const_found, 1)
	testing.expect_value(t, const_diagnostics.messages[0].message, "Cannot assign value '5' of type 'i32' to 'f64' in a constant declaration")
	named := [?]Declare_Value{{value = Operand{type = i32, constant = operator_const(t, artifact, i32, "5")}, spelling = "five", name = "five"}}
	named_types := [?]Type_ID{0}
	named_diagnostics: declare_case
	named_found, named_error := check_declare(artifact, names[:], f64, "", named[:], false, true, {}, declare_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:], named_types[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named_found, 2)
	testing.expect_value(t, named_diagnostics.messages[0].message, "Cannot assign 'five' of type 'i32' to 'f64'")
	testing.expect_value(t, named_diagnostics.messages[1].message, "Cannot assign value 'five' of type 'i32' to 'f64' in a constant declaration")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_check_constant_spellings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	u8 := operator_int(t, artifact, false, 8)
	i8 := operator_int(t, artifact, true, 8)
	if int_type == 0 || u8 == 0 || i8 == 0 {
		return
	}
	names := [?]Declare_Name{{name = "C"}}
	call := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "len(s)"}}
	types := [?]Type_ID{0}
	diagnostics: declare_case
	found, check_error := check_declare(artifact, names[:], 0, "", call[:], false, true, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "'len(s)' is not a compile-time known constant")
	testing.expect_value(t, types[0], Type_ID(0))
	broken := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "s + 1", poisoned = true}}
	broken_types := [?]Type_ID{0}
	broken_diagnostics: declare_case
	broken_found, broken_error := check_declare(artifact, names[:], int_type, "", broken[:], false, true, {}, declare_description(), scratch, broken_diagnostics.messages[:], broken_diagnostics.labels[:], broken_diagnostics.text[:], broken_types[:])
	testing.expect_value(t, broken_error, Error.None)
	testing.expect_value(t, broken_found, 1)
	testing.expect_value(t, broken_diagnostics.messages[0].message, "Invalid declaration value 's + 1'")
	testing.expect_value(t, broken_types[0], int_type)
	quiet := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "s + 1", poisoned = true, only_undeclared = true}}
	quiet_types := [?]Type_ID{0}
	quiet_diagnostics: declare_case
	quiet_found, quiet_error := check_declare(artifact, names[:], int_type, "", quiet[:], false, true, {}, declare_description(), scratch, quiet_diagnostics.messages[:], quiet_diagnostics.labels[:], quiet_diagnostics.text[:], quiet_types[:])
	testing.expect_value(t, quiet_error, Error.None)
	testing.expect_value(t, quiet_found, 0)
	testing.expect_value(t, quiet_types[0], int_type)
	big := [?]Declare_Value{declare_value(t, artifact, "300")}
	big[0].spelling = "big"
	big[0].name = "big"
	big_types := [?]Type_ID{0}
	big_diagnostics: declare_case
	big_found, big_error := check_declare(artifact, names[:], u8, "", big[:], false, true, {}, declare_description(), scratch, big_diagnostics.messages[:], big_diagnostics.labels[:], big_diagnostics.text[:], big_types[:])
	testing.expect_value(t, big_error, Error.None)
	testing.expect_value(t, big_found, 2)
	testing.expect_value(t, big_diagnostics.messages[0].message, "Cannot assign 'big' of type 'untyped integer' to 'u8'")
	testing.expect_value(t, big_diagnostics.messages[1].message, "Cannot convert numeric value '300' from 'big' to 'u8' from 'untyped integer'")
	testing.expect_value(t, big_diagnostics.messages[1].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	small := [?]Declare_Value{declare_value(t, artifact, "-200")}
	small_types := [?]Type_ID{0}
	small_diagnostics: declare_case
	small_found, small_error := check_declare(artifact, names[:], i8, "", small[:], false, true, {}, declare_description(), scratch, small_diagnostics.messages[:], small_diagnostics.labels[:], small_diagnostics.text[:], small_types[:])
	testing.expect_value(t, small_error, Error.None)
	testing.expect_value(t, small_found, 1)
	testing.expect_value(t, small_diagnostics.messages[0].message, "Cannot convert numeric value '-200' from '-200' to 'i8' from 'untyped integer'")
	testing.expect_value(t, small_diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'i8' is '-128'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_skip_poisoned_values :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	names := [?]Declare_Name{{name = "y"}}
	broken := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "s + 1", poisoned = true}}
	types := [?]Type_ID{0}
	diagnostics: declare_case
	found, check_error := check_declare(artifact, names[:], int_type, "", broken[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], int_type)
	target_diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("y", int_type, true)}
	target_found, target_error := check_assign(artifact, targets[:], broken[:], false, .None, {}, {}, declare_description(), scratch, target_diagnostics.messages[:], target_diagnostics.labels[:], target_diagnostics.text[:])
	testing.expect_value(t, target_error, Error.None)
	testing.expect_value(t, target_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
poisoned_values_skip_classification :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	names := [?]Declare_Name{{name = "y"}}
	empty := [?]Declare_Value{{spelling = "nowhere", poisoned = true}}
	types := [?]Type_ID{0}
	diagnostics: declare_case
	found, check_error := check_declare(artifact, names[:], 0, "", empty[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], Type_ID(0))
	assign_diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("y", int_type, true)}
	assign_found, assign_error := check_assign(artifact, targets[:], empty[:], false, .None, {}, {}, declare_description(), scratch, assign_diagnostics.messages[:], assign_diagnostics.labels[:], assign_diagnostics.text[:])
	testing.expect_value(t, assign_error, Error.None)
	testing.expect_value(t, assign_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_convert_before_domain :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	diagnostics: declare_case
	flag := [?]Assign_Target{declare_target("b", boolean, true)}
	one := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, flag[:], one[:], false, .Add, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(private="package")
declare_union :: proc(t: ^testing.T, artifact: Artifact, variants: []Type_ID) -> Type_ID {
	root, _ := artifact_scope(artifact, 0, .Package)
	members, scope_error := artifact_scope(artifact, root, .Block)
	if !testing.expect_value(t, scope_error, Error.None) || members == 0 {
		return 0
	}
	for variant in variants {
		_, symbol_error := artifact_symbol(artifact, "_", members, .Variable, variant, false, {})
		if !testing.expect_value(t, symbol_error, Error.None) {
			return 0
		}
	}
	tagged, union_error := artifact_union(artifact, members)
	if !testing.expect_value(t, union_error, Error.None) {
		return 0
	}
	return tagged
}

@(test)
declares_report_aggregate_goal_untyped_head :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	members, scope_error := artifact_scope(artifact, root, .Block)
	if !testing.expect_value(t, scope_error, Error.None) || members == 0 {
		return
	}
	made, made_error := artifact_struct(artifact, members)
	if !testing.expect_value(t, made_error, Error.None) || made == 0 {
		return
	}
	// Named goals carry a type name in the real pipeline, so the
	// fixture binds one for the spelling to resolve through.
	_, s_name_error := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	if !testing.expect_value(t, s_name_error, Error.None) {
		return
	}
	// Untyped values toward aggregate goals take the reference
	// head with no `got` tail, unlike scalar goals.
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{declare_value(t, artifact, "1")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "S", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_union_variant_match :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "a"}}
	values := [?]Declare_Value{declare_value(t, artifact, "7")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], tagged, "Value", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], tagged)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_union_typed_variant :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "a"}}
	values := [?]Declare_Value{{value = Operand{type = int_type}, spelling = "i", folded = "i"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], tagged, "Value", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], tagged)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_union_typed_mismatch :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	f64, _ := artifact_float(artifact, 64)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || f64 == 0 || tagged == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "c"}}
	values := [?]Declare_Value{{value = Operand{type = f64}, spelling = "f", folded = "f"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], tagged, "Value", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'f' of type 'f64' to 'Value' in a variable declaration")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_union_unlisted :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "c"}}
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	values := [?]Declare_Value{{value = Operand{constant = half}, spelling = "1.5", folded = "1.5"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], tagged, "Value", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1.5' to 'Value' from 'untyped float'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "'Value' is a union which only accepts the following types:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t'int' or 'string'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_report_union_ambiguous :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	small := operator_int(t, artifact, false, 8)
	wide := operator_int(t, artifact, false, 16)
	tagged := declare_union(t, artifact, {small, wide})
	if small == 0 || wide == 0 || tagged == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "a"}}
	values := [?]Declare_Value{declare_value(t, artifact, "1")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], tagged, "A", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'A' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "Ambiguous type conversion to 'A', which variant did you mean:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t'u8' or 'u16'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_report_union_close_variant :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "c"}}
	values := [?]Declare_Value{{value = Operand{constant = operator_bool_const(t, artifact, 0, true)}, spelling = "true", folded = "true"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], tagged, "Value", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'int' from 'untyped bool'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_union_nil :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	if int_type == 0 || string_type == 0 || tagged == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "c"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], tagged, "Value", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], tagged)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_untyped_nil :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], 0, "", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM025")
	testing.expect_value(t, diagnostics.messages[0].message, "Invalid use of untyped nil in variable declaration")
	testing.expect_value(t, types[0], Type_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_nil_constant :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "X"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], 0, "", values[:], false, true, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "'nil' is not a compile-time known constant")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_nil_to_integer :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], int_type, "int", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_nil_pointer :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, int_type)
	if int_type == 0 || pointer == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "p"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], pointer, "", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], pointer)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_accept_nil_pointer :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, int_type)
	if int_type == 0 || pointer == 0 {
		return
	}
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("p", pointer, true)}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_reject_nil_to_integer :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("x", int_type, true)}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(private="package")
declare_distinct :: proc(t: ^testing.T, artifact: Artifact, base: Type_ID) -> Type_ID {
	id, error := artifact_distinct(artifact, base)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(test)
declares_accept_distinct_base_value :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	made := declare_distinct(t, artifact, int_type)
	if int_type == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{declare_value(t, artifact, "7")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], made)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_distinct_typed_mismatch :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	made := declare_distinct(t, artifact, i32)
	if i32 == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{value = Operand{type = i32}, spelling = "y", folded = "y"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'i32' to 'D' in a variable declaration")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_distinct_typed_mismatch_without_note :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	small := operator_int(t, artifact, false, 8)
	made := declare_distinct(t, artifact, i32)
	if i32 == 0 || small == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{value = Operand{type = small}, spelling = "y", folded = "y"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'u8' to 'D' in a variable declaration")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_suggest_distinct_cast :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	made := declare_distinct(t, artifact, i32)
	if i32 == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	targets := [?]Assign_Target{{name = "x", type = made, type_spelling = "D", mutable = true}}
	values := [?]Declare_Value{{value = Operand{type = i32}, spelling = "y", folded = "y"}}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'i32' to 'D' in assignment")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_distinct_nil :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, int_type)
	made := declare_distinct(t, artifact, pointer)
	if int_type == 0 || pointer == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], made)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_distinct_nil :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	made := declare_distinct(t, artifact, int_type)
	if int_type == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'D' from 'untyped nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_enum_nil :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	color := operator_enum(t, artifact, "0", "2")
	if color == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], color, "C", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], color)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_generic_int_source :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	generic := operator_int(t, artifact, true, 0)
	small := operator_int(t, artifact, false, 8)
	if generic == 0 || small == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{value = Operand{type = generic}, spelling = "y", folded = "y"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], small, "u8", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'y' of type 'int' to 'u8' in a variable declaration")
	unsigned := operator_int(t, artifact, false, 0)
	if unsigned == 0 {
		return
	}
	uint_diagnostics: declare_case
	uint_values := [?]Declare_Value{{value = Operand{type = unsigned}, spelling = "y", folded = "y"}}
	uint_types := [?]Type_ID{0}
	uint_found, uint_error := check_declare(artifact, names[:], small, "u8", uint_values[:], false, false, {}, declare_description(), scratch, uint_diagnostics.messages[:], uint_diagnostics.labels[:], uint_diagnostics.text[:], uint_types[:])
	testing.expect_value(t, uint_error, Error.None)
	testing.expect_value(t, uint_found, 1)
	testing.expect_value(t, uint_diagnostics.messages[0].message, "Cannot assign value 'y' of type 'uint' to 'u8' in a variable declaration")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_nonconstant_typed_source :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	generic := operator_int(t, artifact, true, 0)
	string_type, _ := artifact_type(artifact, .String)
	if generic == 0 || string_type == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "X"}}
	values := [?]Declare_Value{{value = Operand{type = generic}, spelling = "y", folded = "y", name = "y"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], string_type, "string", values[:], false, true, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign 'y' of type 'int' to 'string'")
	testing.expect_value(t, diagnostics.messages[1].message, "'y' is not a compile-time known constant")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_generic_int_const_source :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	generic := operator_int(t, artifact, true, 0)
	f64, _ := artifact_float(artifact, 64)
	if generic == 0 || f64 == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	named := [?]Declare_Value{{value = Operand{type = generic, constant = operator_const(t, artifact, generic, "5")}, spelling = "why", name = "why"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], f64, "", named[:], false, true, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign 'why' of type 'int' to 'f64'")
	testing.expect_value(t, diagnostics.messages[1].message, "Cannot assign value 'why' of type 'int' to 'f64' in a constant declaration")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_distinct_union_value :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	string_type := operator_string(t, artifact)
	tagged := declare_union(t, artifact, {int_type, string_type})
	made := declare_distinct(t, artifact, tagged)
	if int_type == 0 || string_type == 0 || tagged == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{declare_value(t, artifact, "7")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, types[0], made)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_report_distinct_union_ambiguous :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	small := operator_int(t, artifact, false, 8)
	wide := operator_int(t, artifact, false, 16)
	tagged := declare_union(t, artifact, {small, wide})
	made := declare_distinct(t, artifact, tagged)
	if small == 0 || wide == 0 || tagged == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{declare_value(t, artifact, "1")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'D' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "Ambiguous type conversion to 'D', which variant did you mean:")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t'u8' or 'u16'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_reject_distinct_overflow_numeric :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	small := operator_int(t, artifact, false, 8)
	made := declare_distinct(t, artifact, small)
	if small == 0 || made == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{declare_value(t, artifact, "300")}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], made, "D", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'D' from 'untyped integer'")
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'D' is '255'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

// Builds one procedure type over fresh scopes with distinct member
// names, mirroring the driver's signature scopes. Conventions pass
// through opaquely exactly as the driver records them.
@(private="package")
declare_proc_type :: proc(t: ^testing.T, artifact: Artifact, convention: string, params: []Type_ID, results: []Type_ID) -> Type_ID {
	root, _ := artifact_scope(artifact, 0, .Package)
	params_scope, _ := artifact_scope(artifact, root, .Block)
	results_scope, _ := artifact_scope(artifact, root, .Block)
	if root == 0 || params_scope == 0 || results_scope == 0 {
		return 0
	}
	member_names := "abcdef"
	for param, i in params {
		if i >= len(member_names) {
			return 0
		}
		if id, error := artifact_symbol(artifact, member_names[i:i + 1], params_scope, .Variable, param, false, {}); id == 0 || error != .None {
			return 0
		}
	}
	for result, i in results {
		if i >= len(member_names) {
			return 0
		}
		if id, error := artifact_symbol(artifact, member_names[i:i + 1], results_scope, .Variable, result, false, {}); id == 0 || error != .None {
			return 0
		}
	}
	sig, sig_error := artifact_proc(artifact, params_scope, results_scope, convention)
	if sig_error != .None {
		return 0
	}
	return sig
}

@(test)
declares_render_proc_mismatch_shapes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	if int_type == 0 || boolean == 0 {
		return
	}
	one_param := [?]Type_ID{int_type}
	one_result := [?]Type_ID{int_type}
	two_results := [?]Type_ID{int_type, boolean}
	multi := declare_proc_type(t, artifact, "", one_param[:], two_results[:])
	single := declare_proc_type(t, artifact, "", one_param[:], one_result[:])
	quiet := declare_proc_type(t, artifact, "", one_param[:], nil)
	cdecl := declare_proc_type(t, artifact, "\"c\"", one_param[:], one_result[:])
	omitted := declare_proc_type(t, artifact, "\"odin\"", one_param[:], one_result[:])
	stdcall := declare_proc_type(t, artifact, "\"stdcall\"", one_param[:], one_result[:])
	if multi == 0 || single == 0 || quiet == 0 || cdecl == 0 || omitted == 0 || stdcall == 0 {
		return
	}
	cases := [?]struct{sig: Type_ID, message: string}{
		{multi, "Cannot assign value 'f' of type 'proc(int) -> (int, bool)' to 'int' in a variable declaration"},
		{single, "Cannot assign value 'f' of type 'proc(int) -> int' to 'int' in a variable declaration"},
		{quiet, "Cannot assign value 'f' of type 'proc(int)' to 'int' in a variable declaration"},
		{cdecl, "Cannot assign value 'f' of type 'proc \"cdecl\" (int) -> int' to 'int' in a variable declaration"},
		{omitted, "Cannot assign value 'f' of type 'proc(int) -> int' to 'int' in a variable declaration"},
		{stdcall, "Cannot assign value 'f' of type 'proc \"stdcall\" (int) -> int' to 'int' in a variable declaration"},
	}
	for shape in cases {
		diagnostics: declare_case
		names := [?]Declare_Name{{name = "x"}}
		values := [?]Declare_Value{{value = Operand{type = shape.sig}, spelling = "f", folded = "f"}}
		types := [?]Type_ID{0}
		found, check_error := check_declare(artifact, names[:], int_type, "int", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
		testing.expect_value(t, check_error, Error.None)
		testing.expect_value(t, found, 1)
		testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
		testing.expect_value(t, diagnostics.messages[0].message, shape.message)
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_report_single_shape_for_const_proc_source :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	one_param := [?]Type_ID{int_type}
	one_result := [?]Type_ID{int_type}
	single := declare_proc_type(t, artifact, "", one_param[:], one_result[:])
	if single == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "X"}}
	values := [?]Declare_Value{{value = Operand{type = single}, spelling = "apply", folded = "apply", name = "apply"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], int_type, "int", values[:], false, true, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign 'apply' of type 'proc(int) -> int' to 'int'")
	testing.expect_value(t, types[0], Type_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_render_proc_source_with_pointer_param :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, int_type)
	if int_type == 0 || pointer == 0 {
		return
	}
	pointer_param := [?]Type_ID{pointer}
	one_result := [?]Type_ID{int_type}
	pointed := declare_proc_type(t, artifact, "", pointer_param[:], one_result[:])
	if pointed == 0 {
		return
	}
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "x"}}
	values := [?]Declare_Value{{value = Operand{type = pointed}, spelling = "f", folded = "f"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], int_type, "int", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign value 'f' of type 'proc(^int) -> int' to 'int' in a variable declaration")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_reject_bad_forms :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("x", i32, true), declare_target("y", i32, true)}
	one := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, targets[:], one[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Assignment count mismatch '2' = '1'")
	invalid_diagnostics: declare_case
	_, invalid_error := check_assign(artifact, targets[:], one[:], false, .Invalid, {}, {}, declare_description(), scratch, invalid_diagnostics.messages[:], invalid_diagnostics.labels[:], invalid_diagnostics.text[:])
	testing.expect_value(t, invalid_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
invalid_type_decl_notes_inference :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "i"}}
	values := [?]Declare_Value{{spelling = "^int", invalid_text = "^int"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], 0, "", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot assign a type '^int' to variable 'i'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tThe type of the variable 'i' cannot be inferred as a type and does not have a default type")
	annotated_diagnostics: declare_case
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	annotated_types := [?]Type_ID{0}
	annotated_found, annotated_error := check_declare(artifact, names[:], int_type, "int", values[:], false, false, {}, declare_description(), scratch, annotated_diagnostics.messages[:], annotated_diagnostics.labels[:], annotated_diagnostics.text[:], annotated_types[:])
	testing.expect_value(t, annotated_error, Error.None)
	testing.expect_value(t, annotated_found, 1)
	testing.expect_value(t, annotated_diagnostics.messages[0].message, "Cannot assign a type '^int' to variable 'i'")
	testing.expect_value(t, len(annotated_diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
invalid_type_const_stays_silent :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: declare_case
	names := [?]Declare_Name{{name = "C"}}
	values := [?]Declare_Value{{spelling = "^nil", invalid_text = "^invalid type"}}
	types := [?]Type_ID{0}
	found, check_error := check_declare(artifact, names[:], 0, "", values[:], false, true, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
declares_accept_plain_nil :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	any_type, any_error := artifact_type(artifact, .Any)
	cstring_type, cstring_error := artifact_type(artifact, .CString)
	typeid_type, typeid_error := artifact_type(artifact, .Typeid)
	if !testing.expect_value(t, any_error, Error.None) || any_type == 0 {
		return
	}
	if !testing.expect_value(t, cstring_error, Error.None) || cstring_type == 0 {
		return
	}
	if !testing.expect_value(t, typeid_error, Error.None) || typeid_type == 0 {
		return
	}
	// `nil` initializes every plain-kind goal: the reference
	// accepts `nil` as the zero value for `any`, `cstring`,
	// and `typeid` alike through the shared nilable predicate.
	goals := [?]Type_ID{any_type, cstring_type, typeid_type}
	for goal in goals {
		diagnostics: declare_case
		names := [?]Declare_Name{{name = "v"}}
		values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
		types := [?]Type_ID{0}
		found, check_error := check_declare(artifact, names[:], goal, "Value", values[:], false, false, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
		testing.expect_value(t, check_error, Error.None)
		testing.expect_value(t, found, 0)
		testing.expect_value(t, types[0], goal)
	}
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_accept_blank_untyped :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("_", 0, true)}
	values := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_reject_blank_nil :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("_", 0, true)}
	values := [?]Declare_Value{{spelling = "nil", folded = "nil", is_nil = true}}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .None, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM016")
	testing.expect_value(t, diagnostics.messages[0].message, "Use of untyped nil in assignment to '_' identifier")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assigns_reject_blank_compound :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	diagnostics: declare_case
	targets := [?]Assign_Target{declare_target("_", 0, true)}
	values := [?]Declare_Value{declare_value(t, artifact, "1")}
	found, check_error := check_assign(artifact, targets[:], values[:], false, .Add, {}, {}, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM025")
	testing.expect_value(t, diagnostics.messages[0].message, "'_' cannot be used as a value")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
