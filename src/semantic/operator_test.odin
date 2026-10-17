package semantic

import "../diagnostic"
import "../target"
import "core:testing"

@(private="package")
operator_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
operator_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

@(private="package")
operator_const :: proc(t: ^testing.T, artifact: Artifact, type: Type_ID, text: string) -> Constant_ID {
	id, error := artifact_constant_integer(artifact, type, text)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
operator_int :: proc(t: ^testing.T, artifact: Artifact, signed: bool, bits: u16) -> Type_ID {
	id, error := artifact_integer(artifact, signed, bits)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
operator_bool :: proc(t: ^testing.T, artifact: Artifact) -> Type_ID {
	id, error := artifact_type(artifact, .Boolean)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
operator_enum :: proc(t: ^testing.T, artifact: Artifact, lower, upper: string) -> Type_ID {
	scratch := context.allocator
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	base, _ := artifact_integer(artifact, true, 0)
	enumeration, _ := artifact_enum(artifact, fields, base)
	if fields == 0 || base == 0 || enumeration == 0 {
		return 0
	}
	low := operator_const(t, artifact, 0, lower)
	high := operator_const(t, artifact, 0, upper)
	entries := [?]Enum_Entry{
		{name = "LOW", value = low, has_value = true, span = {}},
		{name = "HIGH", value = high, has_value = true, span = {}},
	}
	diagnostics: operator_case
	_, check_error := check_enum_values(artifact, enumeration, entries[:], operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	if !testing.expect_value(t, check_error, Error.None) {
		return 0
	}
	return enumeration
}

@(private="package")
operator_string :: proc(t: ^testing.T, artifact: Artifact) -> Type_ID {
	id, error := artifact_type(artifact, .String)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
operator_string_const :: proc(t: ^testing.T, artifact: Artifact, type: Type_ID, text: string) -> Constant_ID {
	id, error := artifact_constant_string(artifact, type, text)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
operator_bool_const :: proc(t: ^testing.T, artifact: Artifact, type: Type_ID, held: bool) -> Constant_ID {
	text := "false"
	if held {
		text = "true"
	}
	id, error := artifact_constant_boolean(artifact, type, text)
	if !testing.expect_value(t, error, Error.None) {
		return 0
	}
	return id
}

@(private="package")
operator_text :: proc(t: ^testing.T, artifact: Artifact, id: Constant_ID) -> string {
	text, error := constant_text(artifact, id)
	if !testing.expect_value(t, error, Error.None) {
		return ""
	}
	return text
}

@(test)
operators_fold_untyped_integers :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	diagnostics: operator_case
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	two := Operand{constant = operator_const(t, artifact, 0, "2")}
	three := Operand{constant = operator_const(t, artifact, 0, "3")}
	sum, _, sum_error := check_binary(artifact, .Add, one, two, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, sum_error, Error.None)
	testing.expect_value(t, sum.type, Type_ID(0))
	testing.expect_value(t, operator_text(t, artifact, sum.constant), "3")
	product, _, product_error := check_binary(artifact, .Mul, sum, three, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, product_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, product.constant), "9")
	seven := Operand{constant = operator_const(t, artifact, 0, "7")}
	quo, _, quo_error := check_binary(artifact, .Quo, seven, two, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, quo_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, quo.constant), "3")
	rem, _, rem_error := check_binary(artifact, .Rem, seven, three, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, rem_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, rem.constant), "1")
	equal, _, equal_error := check_binary(artifact, .Eq, one, one, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal.type, boolean)
	testing.expect_value(t, operator_text(t, artifact, equal.constant), "true")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_mix_untyped_floats :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	three_halves, halves_error := artifact_constant_rational(artifact, 0, "3/2")
	testing.expect_value(t, halves_error, Error.None)
	if three_halves == 0 {
		return
	}
	half := Operand{constant = three_halves}
	diagnostics: operator_case
	sum, _, sum_error := check_binary(artifact, .Add, one, half, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, sum_error, Error.None)
	testing.expect_value(t, sum.type, Type_ID(0))
	testing.expect_value(t, operator_text(t, artifact, sum.constant), "5/2")
	quo, _, quo_error := check_binary(artifact, .Quo, half, one, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, quo_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, quo.constant), "3/2")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_convert_untyped_to_typed :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	boolean := operator_bool(t, artifact)
	if u8 == 0 || boolean == 0 {
		return
	}
	one := Operand{type = u8, constant = operator_const(t, artifact, u8, "1")}
	two := Operand{constant = operator_const(t, artifact, 0, "2")}
	diagnostics: operator_case
	sum, _, sum_error := check_binary(artifact, .Add, one, two, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, sum_error, Error.None)
	testing.expect_value(t, sum.type, u8)
	testing.expect_value(t, operator_text(t, artifact, sum.constant), "3")
	full := Operand{type = u8, constant = operator_const(t, artifact, u8, "255")}
	overflow_diagnostics: operator_case
	_, overflow_found, overflow_error := check_binary(artifact, .Add, full, one, boolean, {}, "", "", operator_description(), scratch, overflow_diagnostics.messages[:], overflow_diagnostics.labels[:], overflow_diagnostics.text[:])
	testing.expect_value(t, overflow_error, Error.None)
	testing.expect_value(t, overflow_found, 1)
	testing.expect_value(t, overflow_diagnostics.messages[0].code, "SEM009")
	f32, _ := artifact_float(artifact, 32)
	mismatch_diagnostics: operator_case
	_, mismatch_found, mismatch_error := check_binary(artifact, .Add, one, Operand{type = f32}, boolean, {}, "", "", operator_description(), scratch, mismatch_diagnostics.messages[:], mismatch_diagnostics.labels[:], mismatch_diagnostics.text[:])
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_found, 1)
	testing.expect_value(t, mismatch_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Mismatched types in binary expression.")
	convert_diagnostics: operator_case
	tru := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	_, convert_found, convert_error := check_binary(artifact, .Add, tru, two, boolean, {}, "", "", operator_description(), scratch, convert_diagnostics.messages[:], convert_diagnostics.labels[:], convert_diagnostics.text[:])
	testing.expect_value(t, convert_error, Error.None)
	testing.expect_value(t, convert_found, 1)
	testing.expect_value(t, convert_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'untyped integer' from 'untyped bool'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_reject_division_by_zero :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	f32, _ := artifact_float(artifact, 32)
	if boolean == 0 || f32 == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	zero := Operand{constant = operator_const(t, artifact, 0, "0")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Quo, one, zero, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Division by zero not allowed.")
	typed_one, _ := artifact_constant_bits(artifact, f32, 32, 0x3F800000)
	typed_zero, _ := artifact_constant_bits(artifact, f32, 32, 0)
	float_diagnostics: operator_case
	_, float_found, float_error := check_binary(artifact, .Quo, Operand{type = f32, constant = typed_one}, Operand{type = f32, constant = typed_zero}, boolean, {}, "", "", operator_description(), scratch, float_diagnostics.messages[:], float_diagnostics.labels[:], float_diagnostics.text[:])
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].code, "SEM009")
}

@(test)
operators_shift_with_unsigned_counts :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u32, _ := artifact_integer(artifact, false, 32)
	i32, _ := artifact_integer(artifact, true, 32)
	boolean := operator_bool(t, artifact)
	if u32 == 0 || i32 == 0 || boolean == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	four := Operand{constant = operator_const(t, artifact, 0, "4")}
	diagnostics: operator_case
	shifted, _, shift_error := check_binary(artifact, .Shl, one, four, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, shift_error, Error.None)
	testing.expect_value(t, shifted.type, Type_ID(0))
	testing.expect_value(t, operator_text(t, artifact, shifted.constant), "16")
	count := Operand{type = u32, constant = operator_const(t, artifact, u32, "2")}
	mixed, _, mixed_error := check_binary(artifact, .Shl, one, count, boolean, {}, "", "2", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, mixed.constant), "4")
	two, _ := artifact_constant_rational(artifact, 0, "20/10")
	whole := Operand{constant = two}
	shifted_whole, _, whole_error := check_binary(artifact, .Shl, one, whole, boolean, {}, "", "2.0", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, shifted_whole.constant), "4")
	half_const, _ := artifact_constant_rational(artifact, 0, "3/2")
	half := Operand{constant = half_const}
	shifted_half, _, half_error := check_binary(artifact, .Shl, half, one, boolean, {}, "1.5", "1", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, half_error, Error.None)
	testing.expect_value(t, shifted_half.type, Type_ID(0))
	testing.expect_value(t, operator_text(t, artifact, shifted_half.constant), "6/2")
	negative := Operand{constant = operator_const(t, artifact, 0, "-1")}
	negative_diagnostics: operator_case
	_, negative_found, negative_error := check_binary(artifact, .Shl, one, negative, boolean, {}, "", "-1", operator_description(), scratch, negative_diagnostics.messages[:], negative_diagnostics.labels[:], negative_diagnostics.text[:])
	testing.expect_value(t, negative_error, Error.None)
	testing.expect_value(t, negative_found, 1)
	testing.expect_value(t, negative_diagnostics.messages[0].message, "Shift amount '-1' cannot be negative")
	signed := Operand{type = i32, constant = operator_const(t, artifact, i32, "2")}
	signed_diagnostics: operator_case
	_, _, signed_error := check_binary(artifact, .Shl, one, signed, boolean, {}, "", "", operator_description(), scratch, signed_diagnostics.messages[:], signed_diagnostics.labels[:], signed_diagnostics.text[:])
	testing.expect_value(t, signed_error, Error.None)
	testing.expect_value(t, signed_diagnostics.messages[0].message, "Shift amount '2' must be an unsigned integer")
	runtime := Operand{type = u32}
	runtime_result, _, runtime_error := check_binary(artifact, .Shl, one, runtime, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, runtime_error, Error.None)
	testing.expect_value(t, runtime_result.type, Type_ID(0))
	testing.expect_value(t, runtime_result.constant, Constant_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_fold_bitwise :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	i8, _ := artifact_integer(artifact, true, 8)
	boolean := operator_bool(t, artifact)
	if u8 == 0 || i8 == 0 || boolean == 0 {
		return
	}
	one := Operand{type = u8, constant = operator_const(t, artifact, u8, "1")}
	two := Operand{type = u8, constant = operator_const(t, artifact, u8, "2")}
	diagnostics: operator_case
	ored, _, or_error := check_binary(artifact, .Bit_Or, one, two, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, or_error, Error.None)
	testing.expect_value(t, ored.type, u8)
	testing.expect_value(t, operator_text(t, artifact, ored.constant), "3")
	twelve := Operand{constant = operator_const(t, artifact, 0, "12")}
	ten := Operand{constant = operator_const(t, artifact, 0, "10")}
	masked, _, mask_error := check_binary(artifact, .And_Not, twelve, ten, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, mask_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, masked.constant), "4")
	negative := Operand{constant = operator_const(t, artifact, 0, "-1")}
	five := Operand{constant = operator_const(t, artifact, 0, "5")}
	infinite, _, infinite_error := check_binary(artifact, .Bit_And, negative, five, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, infinite_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, infinite.constant), "5")
	full := Operand{type = u8, constant = operator_const(t, artifact, u8, "0")}
	flipped, _, flip_error := check_unary(artifact, .Complement, full, {}, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, flip_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, flipped.constant), "255")
	neg := Operand{type = i8, constant = operator_const(t, artifact, i8, "-1")}
	signed_result, _, signed_error := check_binary(artifact, .Bit_And, neg, Operand{type = i8, constant = operator_const(t, artifact, i8, "1")}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, signed_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, signed_result.constant), "1")
	bare := Operand{constant = operator_const(t, artifact, 0, "5")}
	untyped_diagnostics: operator_case
	_, _, untyped_error := check_unary(artifact, .Complement, bare, {}, operator_description(), scratch, untyped_diagnostics.messages[:], untyped_diagnostics.labels[:], untyped_diagnostics.text[:])
	testing.expect_value(t, untyped_error, Error.None)
	testing.expect_value(t, untyped_diagnostics.messages[0].message, "Bitwise not cannot be applied to untyped constants '~5'.")
	tru := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	always, _, always_error := check_unary(artifact, .Complement, tru, {}, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, always_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, always.constant), "true")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_fold_floats_exactly :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	f32, _ := artifact_float(artifact, 32)
	if boolean == 0 || f32 == 0 {
		return
	}
	half_bits, _ := artifact_constant_bits(artifact, f32, 32, 0x3FC00000)
	three_halves, _ := artifact_constant_bits(artifact, f32, 32, 0x40400000)
	diagnostics: operator_case
	sum, _, sum_error := check_binary(artifact, .Add, Operand{type = f32, constant = half_bits}, Operand{type = f32, constant = three_halves}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, sum_error, Error.None)
	testing.expect_value(t, sum.type, f32)
	payload, payload_error := constant_info(artifact, sum.constant)
	testing.expect_value(t, payload_error, Error.None)
	testing.expect_value(t, payload.payload, u64(0x40900000))
	tenth, _ := artifact_constant_bits(artifact, f32, 32, 0x3DCCCCCD)
	fifth, _ := artifact_constant_bits(artifact, f32, 32, 0x3E4CCCCD)
	rounded, _, rounded_error := check_binary(artifact, .Add, Operand{type = f32, constant = tenth}, Operand{type = f32, constant = fifth}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, rounded_error, Error.None)
	rounded_info, _ := constant_info(artifact, rounded.constant)
	testing.expect_value(t, rounded_info.payload, u64(0x3E99999A))
	biggest, _ := artifact_constant_bits(artifact, f32, 32, 0x7F7FFFFF)
	inf, _, inf_error := check_binary(artifact, .Add, Operand{type = f32, constant = biggest}, Operand{type = f32, constant = biggest}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, inf_error, Error.None)
	inf_info, _ := constant_info(artifact, inf.constant)
	testing.expect_value(t, inf_info.payload, u64(0x7F800000))
	nan, _, nan_error := check_binary(artifact, .Sub, inf, inf, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, nan_error, Error.None)
	nan_info, _ := constant_info(artifact, nan.constant)
	testing.expect_value(t, nan_info.payload, u64(0xFFC00000))
	neg_zero, _ := artifact_constant_bits(artifact, f32, 32, 0x80000000)
	zero_sum, _, zero_error := check_binary(artifact, .Add, Operand{type = f32, constant = neg_zero}, Operand{type = f32, constant = neg_zero}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, zero_error, Error.None)
	zero_info, _ := constant_info(artifact, zero_sum.constant)
	testing.expect_value(t, zero_info.payload, u64(0x80000000))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_across_domains :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	three_halves, halves_error := artifact_constant_rational(artifact, 0, "3/2")
	testing.expect_value(t, halves_error, Error.None)
	if three_halves == 0 {
		return
	}
	one_float := Operand{constant = three_halves}
	diagnostics: operator_case
	equal, _, equal_error := check_binary(artifact, .Eq, one, one_float, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, equal_error, Error.None)
	testing.expect_value(t, equal.type, boolean)
	testing.expect_value(t, operator_text(t, artifact, equal.constant), "false")
	tru := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	fals := Operand{constant = operator_bool_const(t, artifact, 0, false)}
	ordered_diagnostics: operator_case
	_, _, ordered_error := check_binary(artifact, .Lt, tru, fals, boolean, {}, "", "", operator_description(), scratch, ordered_diagnostics.messages[:], ordered_diagnostics.labels[:], ordered_diagnostics.text[:])
	testing.expect_value(t, ordered_error, Error.None)
	testing.expect_value(t, ordered_diagnostics.messages[0].code, "SEM009")
	boolean_equal, _, boolean_error := check_binary(artifact, .Eq, tru, fals, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, boolean_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, boolean_equal.constant), "false")
	string_type, _ := artifact_type(artifact, .String)
	words, _, words_error := check_binary(artifact, .Lt, Operand{type = string_type}, Operand{type = string_type}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, words_error, Error.None)
	testing.expect_value(t, words.type, boolean)
	testing.expect_value(t, words.constant, Constant_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_keep_enums_in_domain :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	enumeration := operator_enum(t, artifact, "3", "5")
	other := operator_enum(t, artifact, "3", "5")
	if boolean == 0 || enumeration == 0 || other == 0 {
		return
	}
	data, _ := artifact_data(artifact)
	if data == nil {
		return
	}
	three := Operand{type = enumeration, constant = data.enum_values[0].value}
	five := Operand{type = enumeration, constant = data.enum_values[1].value}
	diagnostics: operator_case
	sum, _, sum_error := check_binary(artifact, .Add, three, five, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, sum_error, Error.None)
	testing.expect_value(t, sum.type, enumeration)
	testing.expect_value(t, operator_text(t, artifact, sum.constant), "8")
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	convert_diagnostics: operator_case
	_, _, convert_error := check_binary(artifact, .Add, three, one, boolean, {}, "", "", operator_description(), scratch, convert_diagnostics.messages[:], convert_diagnostics.labels[:], convert_diagnostics.text[:])
	testing.expect_value(t, convert_error, Error.None)
	testing.expect_value(t, convert_diagnostics.messages[0].code, "SEM009")
	rival := Operand{type = other, constant = data.enum_values[2].value}
	mismatch_diagnostics: operator_case
	_, _, mismatch_error := check_binary(artifact, .Add, three, rival, boolean, {}, "", "", operator_description(), scratch, mismatch_diagnostics.messages[:], mismatch_diagnostics.labels[:], mismatch_diagnostics.text[:])
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Mismatched types in binary expression.")
	rem_diagnostics: operator_case
	_, _, rem_error := check_binary(artifact, .Rem, three, five, boolean, {}, "", "", operator_description(), scratch, rem_diagnostics.messages[:], rem_diagnostics.labels[:], rem_diagnostics.text[:])
	testing.expect_value(t, rem_error, Error.None)
	testing.expect_value(t, rem_diagnostics.messages[0].message, "Operator '%' is only allowed with integers.")
	shift_diagnostics: operator_case
	_, _, shift_error := check_binary(artifact, .Shl, three, one, boolean, {}, "", "", operator_description(), scratch, shift_diagnostics.messages[:], shift_diagnostics.labels[:], shift_diagnostics.text[:])
	testing.expect_value(t, shift_error, Error.None)
	testing.expect_value(t, shift_diagnostics.messages[0].code, "SEM009")
	less, _, less_error := check_binary(artifact, .Lt, three, five, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, less_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, less.constant), "true")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_check_unary_shapes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	u8 := operator_int(t, artifact, false, 8)
	i8, _ := artifact_integer(artifact, true, 8)
	boolean := operator_bool(t, artifact)
	if u8 == 0 || i8 == 0 || boolean == 0 {
		return
	}
	diagnostics: operator_case
	big := Operand{type = u8, constant = operator_const(t, artifact, u8, "200")}
	unsigned_diagnostics: operator_case
	_, _, unsigned_error := check_unary(artifact, .Neg, big, {}, operator_description(), scratch, unsigned_diagnostics.messages[:], unsigned_diagnostics.labels[:], unsigned_diagnostics.text[:])
	testing.expect_value(t, unsigned_error, Error.None)
	testing.expect_value(t, unsigned_diagnostics.messages[0].code, "SEM010")
	low := Operand{type = i8, constant = operator_const(t, artifact, i8, "-128")}
	range_diagnostics: operator_case
	_, _, range_error := check_unary(artifact, .Neg, low, {}, operator_description(), scratch, range_diagnostics.messages[:], range_diagnostics.labels[:], range_diagnostics.text[:])
	testing.expect_value(t, range_error, Error.None)
	testing.expect_value(t, range_diagnostics.messages[0].code, "SEM009")
	tru := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	flipped, _, flip_error := check_unary(artifact, .Not, tru, {}, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, flip_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, flipped.constant), "false")
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	not_diagnostics: operator_case
	_, _, not_error := check_unary(artifact, .Not, one, {}, operator_description(), scratch, not_diagnostics.messages[:], not_diagnostics.labels[:], not_diagnostics.text[:])
	testing.expect_value(t, not_error, Error.None)
	testing.expect_value(t, not_diagnostics.messages[0].message, "Operator '!' is only allowed on boolean expressions.")
	identity, _, identity_error := check_unary(artifact, .Pos, one, {}, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, identity_error, Error.None)
	testing.expect_value(t, identity.constant, one.constant)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_fold_bool_logic :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	tru := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	fals := Operand{constant = operator_bool_const(t, artifact, 0, false)}
	diagnostics: operator_case
	conjunction, _, and_error := check_binary(artifact, .And, tru, fals, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, and_error, Error.None)
	testing.expect_value(t, conjunction.type, boolean)
	testing.expect_value(t, operator_text(t, artifact, conjunction.constant), "false")
	typed_tru := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	typed_var := Operand{type = boolean}
	disjunction, _, or_error := check_binary(artifact, .Or, typed_tru, typed_var, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, or_error, Error.None)
	testing.expect_value(t, disjunction.type, boolean)
	testing.expect_value(t, disjunction.constant, Constant_ID(0))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_reject_bad_shapes :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	pointer_base := operator_int(t, artifact, false, 8)
	pointer, _ := artifact_pointer(artifact, pointer_base)
	if boolean == 0 || pointer_base == 0 || pointer == 0 {
		return
	}
	diagnostics: operator_case
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	_, _, kind_error := check_binary(artifact, .Invalid, one, one, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, kind_error, Error.Invalid_Kind)
	_, _, empty_error := check_binary(artifact, .Add, Operand{}, one, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, empty_error, Error.Invalid_Value)
	_, _, bool_error := check_binary(artifact, .Add, one, one, 0, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, bool_error, Error.Invalid_Type)
	pointed := Operand{type = pointer}
	_, undefined_found, undefined_error := check_binary(artifact, .Add, pointed, one, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, undefined_error, Error.None)
	testing.expect_value(t, undefined_found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	_, _, unary_error := check_unary(artifact, .Invalid, one, {}, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, unary_error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_route_bool_arithmetic :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || i32 == 0 {
		return
	}
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	ub_true := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	ui_one := Operand{constant = operator_const(t, artifact, 0, "1")}
	ti_one := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	diagnostics: operator_case
	_, both_found, both_error := check_binary(artifact, .Add, tb, tb, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, both_error, Error.None)
	testing.expect_value(t, both_found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '+' is only allowed with numeric expressions.")
	mixed_diagnostics: operator_case
	_, mixed_found, mixed_error := check_binary(artifact, .Add, tb, ub_true, boolean, {}, "", "", operator_description(), scratch, mixed_diagnostics.messages[:], mixed_diagnostics.labels[:], mixed_diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "Operator '+' is only allowed with numeric expressions.")
	naked_diagnostics: operator_case
	_, naked_found, naked_error := check_binary(artifact, .Add, ub_true, ub_true, boolean, {}, "", "", operator_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, "Operator '+' is only allowed with numeric expressions.")
	bool_target_diagnostics: operator_case
	_, bool_target_found, bool_target_error := check_binary(artifact, .Add, tb, ui_one, boolean, {}, "", "", operator_description(), scratch, bool_target_diagnostics.messages[:], bool_target_diagnostics.labels[:], bool_target_diagnostics.text[:])
	testing.expect_value(t, bool_target_error, Error.None)
	testing.expect_value(t, bool_target_found, 1)
	testing.expect_value(t, bool_target_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'bool' from 'untyped integer'")
	typed_target_diagnostics: operator_case
	_, typed_target_found, typed_target_error := check_binary(artifact, .Add, ub_true, ti_one, boolean, {}, "", "", operator_description(), scratch, typed_target_diagnostics.messages[:], typed_target_diagnostics.labels[:], typed_target_diagnostics.text[:])
	testing.expect_value(t, typed_target_error, Error.None)
	testing.expect_value(t, typed_target_found, 1)
	testing.expect_value(t, typed_target_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	clash_diagnostics: operator_case
	_, clash_found, clash_error := check_binary(artifact, .Add, tb, ti_one, boolean, {}, "", "", operator_description(), scratch, clash_diagnostics.messages[:], clash_diagnostics.labels[:], clash_diagnostics.text[:])
	testing.expect_value(t, clash_error, Error.None)
	testing.expect_value(t, clash_found, 1)
	testing.expect_value(t, clash_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Mismatched types in binary expression.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_route_bool_comparison :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || i32 == 0 {
		return
	}
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	ub_true := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	ui_one := Operand{constant = operator_const(t, artifact, 0, "1")}
	ti_one := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	bool_target_diagnostics: operator_case
	_, bool_target_found, bool_target_error := check_binary(artifact, .Eq, tb, ui_one, boolean, {}, "", "", operator_description(), scratch, bool_target_diagnostics.messages[:], bool_target_diagnostics.labels[:], bool_target_diagnostics.text[:])
	testing.expect_value(t, bool_target_error, Error.None)
	testing.expect_value(t, bool_target_found, 1)
	testing.expect_value(t, bool_target_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'bool' from 'untyped integer'")
	naked_diagnostics: operator_case
	_, naked_found, naked_error := check_binary(artifact, .Eq, ub_true, ui_one, boolean, {}, "", "", operator_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'untyped integer' from 'untyped bool'")
	clash_diagnostics: operator_case
	_, clash_found, clash_error := check_binary(artifact, .Eq, tb, ti_one, boolean, {}, "", "", operator_description(), scratch, clash_diagnostics.messages[:], clash_diagnostics.labels[:], clash_diagnostics.text[:])
	testing.expect_value(t, clash_error, Error.None)
	testing.expect_value(t, clash_found, 1)
	testing.expect_value(t, clash_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Mismatched types in binary expression.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_route_bool_remainder :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || i32 == 0 {
		return
	}
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	ub_true := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	ui_one := Operand{constant = operator_const(t, artifact, 0, "1")}
	ti_one := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	both_diagnostics: operator_case
	_, both_found, both_error := check_binary(artifact, .Rem, ub_true, ub_true, boolean, {}, "", "", operator_description(), scratch, both_diagnostics.messages[:], both_diagnostics.labels[:], both_diagnostics.text[:])
	testing.expect_value(t, both_error, Error.None)
	testing.expect_value(t, both_found, 1)
	testing.expect_value(t, both_diagnostics.messages[0].message, "Operator '%' is only allowed with integers.")
	left_diagnostics: operator_case
	_, left_found, left_error := check_binary(artifact, .Rem, tb, ui_one, boolean, {}, "", "", operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'bool' from 'untyped integer'")
	right_diagnostics: operator_case
	_, right_found, right_error := check_binary(artifact, .Rem, ui_one, tb, boolean, {}, "", "", operator_description(), scratch, right_diagnostics.messages[:], right_diagnostics.labels[:], right_diagnostics.text[:])
	testing.expect_value(t, right_error, Error.None)
	testing.expect_value(t, right_found, 1)
	testing.expect_value(t, right_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'bool' from 'untyped integer'")
	clash_diagnostics: operator_case
	_, clash_found, clash_error := check_binary(artifact, .Rem, tb, ti_one, boolean, {}, "", "", operator_description(), scratch, clash_diagnostics.messages[:], clash_diagnostics.labels[:], clash_diagnostics.text[:])
	testing.expect_value(t, clash_error, Error.None)
	testing.expect_value(t, clash_found, 1)
	testing.expect_value(t, clash_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Mismatched types in binary expression.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_route_bool_shifts :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	u32 := operator_int(t, artifact, false, 32)
	if boolean == 0 || u32 == 0 {
		return
	}
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	ub_true := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	ui_one := Operand{constant = operator_const(t, artifact, 0, "1")}
	count := Operand{type = u32, constant = operator_const(t, artifact, u32, "1")}
	left_diagnostics: operator_case
	_, left_found, left_error := check_binary(artifact, .Shl, ub_true, ui_one, boolean, {}, "", "", operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'untyped integer' from 'untyped bool'")
	right_diagnostics: operator_case
	_, right_found, right_error := check_binary(artifact, .Shl, ui_one, ub_true, boolean, {}, "", "", operator_description(), scratch, right_diagnostics.messages[:], right_diagnostics.labels[:], right_diagnostics.text[:])
	testing.expect_value(t, right_error, Error.None)
	testing.expect_value(t, right_found, 1)
	testing.expect_value(t, right_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'untyped integer' from 'untyped bool'")
	shifted_diagnostics: operator_case
	_, shifted_found, shifted_error := check_binary(artifact, .Shl, tb, count, boolean, {}, "b", "", operator_description(), scratch, shifted_diagnostics.messages[:], shifted_diagnostics.labels[:], shifted_diagnostics.text[:])
	testing.expect_value(t, shifted_error, Error.None)
	testing.expect_value(t, shifted_found, 1)
	testing.expect_value(t, shifted_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, shifted_diagnostics.messages[0].message, "Shifted operand 'b' must be an integer")
	amount_diagnostics: operator_case
	_, amount_found, amount_error := check_binary(artifact, .Shl, ui_one, tb, boolean, {}, "", "", operator_description(), scratch, amount_diagnostics.messages[:], amount_diagnostics.labels[:], amount_diagnostics.text[:])
	testing.expect_value(t, amount_error, Error.None)
	testing.expect_value(t, amount_found, 1)
	testing.expect_value(t, amount_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, amount_diagnostics.messages[0].message, "Shift amount 'true' must be an unsigned integer")
	range_diagnostics: operator_case
	huge := Operand{constant = operator_const(t, artifact, 0, "2000")}
	_, range_found, range_error := check_binary(artifact, .Shl, ui_one, huge, boolean, {}, "", "", operator_description(), scratch, range_diagnostics.messages[:], range_diagnostics.labels[:], range_diagnostics.text[:])
	testing.expect_value(t, range_error, Error.None)
	testing.expect_value(t, range_found, 1)
	testing.expect_value(t, range_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, range_diagnostics.messages[0].message, "Shift amount '2000' must be <= 1024")
	trunc_diagnostics: operator_case
	three_halves, _ := artifact_constant_rational(artifact, 0, "3/2")
	fraction := Operand{constant = three_halves}
	_, trunc_found, trunc_error := check_binary(artifact, .Shl, ui_one, fraction, boolean, {}, "", "1.5", operator_description(), scratch, trunc_diagnostics.messages[:], trunc_diagnostics.labels[:], trunc_diagnostics.text[:])
	testing.expect_value(t, trunc_error, Error.None)
	testing.expect_value(t, trunc_found, 1)
	testing.expect_value(t, trunc_diagnostics.messages[0].message, "Shift amount '1.5' must be <= 1024")
	below_diagnostics: operator_case
	neg_two, _ := artifact_constant_rational(artifact, 0, "-20/10")
	below := Operand{constant = neg_two}
	_, below_found, below_error := check_binary(artifact, .Shl, ui_one, below, boolean, {}, "", "-2.0", operator_description(), scratch, below_diagnostics.messages[:], below_diagnostics.labels[:], below_diagnostics.text[:])
	testing.expect_value(t, below_error, Error.None)
	testing.expect_value(t, below_found, 1)
	testing.expect_value(t, below_diagnostics.messages[0].message, "Shift amount '-2.0' must be <= 1024")
	far_diagnostics: operator_case
	huge_whole, _ := artifact_constant_rational(artifact, 0, "20000/10")
	far := Operand{constant = huge_whole}
	_, far_found, far_error := check_binary(artifact, .Shl, ui_one, far, boolean, {}, "", "2000.0", operator_description(), scratch, far_diagnostics.messages[:], far_diagnostics.labels[:], far_diagnostics.text[:])
	testing.expect_value(t, far_error, Error.None)
	testing.expect_value(t, far_found, 1)
	testing.expect_value(t, far_diagnostics.messages[0].message, "Shift amount '2000.0' must be <= 1024")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_concat_strings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	if boolean == 0 || string_type == 0 {
		return
	}
	foo := Operand{constant = operator_string_const(t, artifact, 0, "foo")}
	bar := Operand{constant = operator_string_const(t, artifact, 0, "bar")}
	diagnostics: operator_case
	joined, _, join_error := check_binary(artifact, .Add, foo, bar, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, join_error, Error.None)
	testing.expect_value(t, joined.type, Type_ID(0))
	testing.expect_value(t, operator_text(t, artifact, joined.constant), "foobar")
	typed := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "typed")}
	bang := Operand{constant = operator_string_const(t, artifact, 0, "!")}
	mixed_diagnostics: operator_case
	greeted, _, greet_error := check_binary(artifact, .Add, typed, bang, boolean, {}, "", "", operator_description(), scratch, mixed_diagnostics.messages[:], mixed_diagnostics.labels[:], mixed_diagnostics.text[:])
	testing.expect_value(t, greet_error, Error.None)
	testing.expect_value(t, greeted.type, string_type)
	testing.expect_value(t, operator_text(t, artifact, greeted.constant), "typed!")
	empty := Operand{constant = operator_string_const(t, artifact, 0, "")}
	bare_diagnostics: operator_case
	still, _, still_error := check_binary(artifact, .Add, empty, empty, boolean, {}, "", "", operator_description(), scratch, bare_diagnostics.messages[:], bare_diagnostics.labels[:], bare_diagnostics.text[:])
	testing.expect_value(t, still_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, still.constant), "")
	flowing := Operand{type = string_type}
	flow_diagnostics: operator_case
	_, flow_found, flow_error := check_binary(artifact, .Add, flowing, bang, boolean, {}, "", "", operator_description(), scratch, flow_diagnostics.messages[:], flow_diagnostics.labels[:], flow_diagnostics.text[:])
	testing.expect_value(t, flow_error, Error.None)
	testing.expect_value(t, flow_found, 1)
	testing.expect_value(t, flow_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, flow_diagnostics.messages[0].message, "String concatenation is only allowed with constant strings")
	sub_diagnostics: operator_case
	_, sub_found, sub_error := check_binary(artifact, .Sub, foo, bar, boolean, {}, "", "", operator_description(), scratch, sub_diagnostics.messages[:], sub_diagnostics.labels[:], sub_diagnostics.text[:])
	testing.expect_value(t, sub_error, Error.None)
	testing.expect_value(t, sub_found, 1)
	testing.expect_value(t, sub_diagnostics.messages[0].message, "Operator '-' is only allowed with numeric expressions.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_strings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || string_type == 0 || i32 == 0 {
		return
	}
	foo := Operand{constant = operator_string_const(t, artifact, 0, "foo")}
	abc := Operand{constant = operator_string_const(t, artifact, 0, "abc")}
	abd := Operand{constant = operator_string_const(t, artifact, 0, "abd")}
	ab := Operand{constant = operator_string_const(t, artifact, 0, "ab")}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	diagnostics: operator_case
	same, _, same_error := check_binary(artifact, .Eq, foo, Operand{constant = operator_string_const(t, artifact, 0, "foo")}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, same_error, Error.None)
	testing.expect_value(t, same.type, boolean)
	testing.expect_value(t, operator_text(t, artifact, same.constant), "true")
	less, _, less_error := check_binary(artifact, .Lt, abc, abd, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, less_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, less.constant), "true")
	prefix, _, prefix_error := check_binary(artifact, .Lt, abc, ab, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, prefix_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, prefix.constant), "false")
	other, _, other_error := check_binary(artifact, .Ne, abd, ab, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, other_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, other.constant), "true")
	letter := Operand{constant = operator_string_const(t, artifact, 0, "a")}
	convert_diagnostics: operator_case
	_, convert_found, convert_error := check_binary(artifact, .Eq, letter, one, boolean, {}, "", "", operator_description(), scratch, convert_diagnostics.messages[:], convert_diagnostics.labels[:], convert_diagnostics.text[:])
	testing.expect_value(t, convert_error, Error.None)
	testing.expect_value(t, convert_found, 1)
	testing.expect_value(t, convert_diagnostics.messages[0].message, `Cannot convert untyped value '"a"' to 'untyped integer' from 'untyped string'`)
	typed_word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "s")}
	typed_diagnostics: operator_case
	_, typed_found, typed_error := check_binary(artifact, .Eq, typed_word, one, boolean, {}, "", "", operator_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'string' from 'untyped integer'")
	held, _, held_error := check_binary(artifact, .Eq, foo, typed_word, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, held.constant), "false")
	clash_diagnostics: operator_case
	_, clash_found, clash_error := check_binary(artifact, .Eq, typed_word, Operand{type = i32}, boolean, {}, "", "", operator_description(), scratch, clash_diagnostics.messages[:], clash_diagnostics.labels[:], clash_diagnostics.text[:])
	testing.expect_value(t, clash_error, Error.None)
	testing.expect_value(t, clash_found, 1)
	testing.expect_value(t, clash_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Mismatched types in binary expression.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_route_string_remainder :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || string_type == 0 || i32 == 0 {
		return
	}
	word := Operand{constant = operator_string_const(t, artifact, 0, "a")}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	typed_word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "s")}
	ti_one := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	both_diagnostics: operator_case
	_, both_found, both_error := check_binary(artifact, .Rem, word, word, boolean, {}, "", "", operator_description(), scratch, both_diagnostics.messages[:], both_diagnostics.labels[:], both_diagnostics.text[:])
	testing.expect_value(t, both_error, Error.None)
	testing.expect_value(t, both_found, 1)
	testing.expect_value(t, both_diagnostics.messages[0].message, "Operator '%' is only allowed with integers.")
	naked_diagnostics: operator_case
	_, naked_found, naked_error := check_binary(artifact, .Rem, word, one, boolean, {}, "", "", operator_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, `Cannot convert untyped value '"a"' to 'untyped integer' from 'untyped string'`)
	typed_diagnostics: operator_case
	_, typed_found, typed_error := check_binary(artifact, .Rem, typed_word, one, boolean, {}, "", "", operator_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'string' from 'untyped integer'")
	clash_diagnostics: operator_case
	_, clash_found, clash_error := check_binary(artifact, .Rem, typed_word, ti_one, boolean, {}, "", "", operator_description(), scratch, clash_diagnostics.messages[:], clash_diagnostics.labels[:], clash_diagnostics.text[:])
	testing.expect_value(t, clash_error, Error.None)
	testing.expect_value(t, clash_found, 1)
	testing.expect_value(t, clash_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Mismatched types in binary expression.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_route_string_bitwise_logical :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	first := Operand{constant = operator_string_const(t, artifact, 0, "a")}
	second := Operand{constant = operator_string_const(t, artifact, 0, "b")}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	ub_true := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Bit_And, first, second, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM010")
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets.")
	or_diagnostics: operator_case
	_, or_found, or_error := check_binary(artifact, .Bit_Or, first, second, boolean, {}, "", "", operator_description(), scratch, or_diagnostics.messages[:], or_diagnostics.labels[:], or_diagnostics.text[:])
	testing.expect_value(t, or_error, Error.None)
	testing.expect_value(t, or_found, 1)
	testing.expect_value(t, or_diagnostics.messages[0].message, "Operator '|' is only allowed with integers, booleans, or bit sets.")
	bool_word_diagnostics: operator_case
	_, bool_word_found, bool_word_error := check_binary(artifact, .Bit_And, tb, first, boolean, {}, "", "", operator_description(), scratch, bool_word_diagnostics.messages[:], bool_word_diagnostics.labels[:], bool_word_diagnostics.text[:])
	testing.expect_value(t, bool_word_error, Error.None)
	testing.expect_value(t, bool_word_found, 1)
	testing.expect_value(t, bool_word_diagnostics.messages[0].message, `Cannot convert untyped value '"a"' to 'bool' from 'untyped string'`)
	naked_diagnostics: operator_case
	_, naked_found, naked_error := check_binary(artifact, .Bit_And, ub_true, one, boolean, {}, "", "", operator_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'untyped integer' from 'untyped bool'")
	logical_diagnostics: operator_case
	_, logical_found, logical_error := check_binary(artifact, .And, first, second, boolean, {}, "", "", operator_description(), scratch, logical_diagnostics.messages[:], logical_diagnostics.labels[:], logical_diagnostics.text[:])
	testing.expect_value(t, logical_error, Error.None)
	testing.expect_value(t, logical_found, 1)
	testing.expect_value(t, logical_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, logical_diagnostics.messages[0].message, "Operator '&&' is only allowed with boolean expressions.")
	mixed_diagnostics: operator_case
	_, mixed_found, mixed_error := check_binary(artifact, .And, tb, one, boolean, {}, "", "", operator_description(), scratch, mixed_diagnostics.messages[:], mixed_diagnostics.labels[:], mixed_diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'bool' from 'untyped integer'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_check_string_unary_shifts :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	u32 := operator_int(t, artifact, false, 32)
	if boolean == 0 || string_type == 0 || u32 == 0 {
		return
	}
	word := Operand{constant = operator_string_const(t, artifact, 0, "a")}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	count := Operand{type = u32, constant = operator_const(t, artifact, u32, "1")}
	typed_word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "s")}
	diagnostics: operator_case
	_, bang_found, bang_error := check_unary(artifact, .Not, word, {}, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, bang_error, Error.None)
	testing.expect_value(t, bang_found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '!' is only allowed on boolean expressions.")
	flip_diagnostics: operator_case
	_, flip_found, flip_error := check_unary(artifact, .Complement, word, {}, operator_description(), scratch, flip_diagnostics.messages[:], flip_diagnostics.labels[:], flip_diagnostics.text[:])
	testing.expect_value(t, flip_error, Error.None)
	testing.expect_value(t, flip_found, 1)
	testing.expect_value(t, flip_diagnostics.messages[0].message, `Bitwise not cannot be applied to untyped constants '~"a"'.`)
	neg_diagnostics: operator_case
	_, neg_found, neg_error := check_unary(artifact, .Neg, word, {}, operator_description(), scratch, neg_diagnostics.messages[:], neg_diagnostics.labels[:], neg_diagnostics.text[:])
	testing.expect_value(t, neg_error, Error.None)
	testing.expect_value(t, neg_found, 1)
	testing.expect_value(t, neg_diagnostics.messages[0].code, "SEM010")
	left_diagnostics: operator_case
	_, left_found, left_error := check_binary(artifact, .Shl, word, one, boolean, {}, "", "", operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].message, `Cannot convert untyped value '"a"' to 'untyped integer' from 'untyped string'`)
	right_diagnostics: operator_case
	_, right_found, right_error := check_binary(artifact, .Shl, one, word, boolean, {}, "", "", operator_description(), scratch, right_diagnostics.messages[:], right_diagnostics.labels[:], right_diagnostics.text[:])
	testing.expect_value(t, right_error, Error.None)
	testing.expect_value(t, right_found, 1)
	testing.expect_value(t, right_diagnostics.messages[0].message, `Cannot convert untyped value '"a"' to 'untyped integer' from 'untyped string'`)
	shifted_diagnostics: operator_case
	_, shifted_found, shifted_error := check_binary(artifact, .Shl, typed_word, count, boolean, {}, "", "", operator_description(), scratch, shifted_diagnostics.messages[:], shifted_diagnostics.labels[:], shifted_diagnostics.text[:])
	testing.expect_value(t, shifted_error, Error.None)
	testing.expect_value(t, shifted_found, 1)
	testing.expect_value(t, shifted_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
unary_reports_call_operands :: proc(t: ^testing.T) {
	diagnostics: operator_case
	found, check_error := check_unary_call_operand("-", "two(1)", {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM010")
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '-' is not allowed with 'two(1)'")
}


