package semantic

import "../diagnostic"
import "../source"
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
operators_fold_untyped_integers :: proc(t: ^testing.T) {	scratch := context.allocator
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
	testing.expect_value(t, diagnostics.messages[0].message, "Division by zero not allowed")
	typed_one, _ := artifact_constant_bits(artifact, f32, 32, 0x3F800000)
	typed_zero, _ := artifact_constant_bits(artifact, f32, 32, 0)
	float_diagnostics: operator_case
	_, float_found, float_error := check_binary(artifact, .Quo, Operand{type = f32, constant = typed_one}, Operand{type = f32, constant = typed_zero}, boolean, {}, "", "", operator_description(), scratch, float_diagnostics.messages[:], float_diagnostics.labels[:], float_diagnostics.text[:])
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].code, "SEM009")
	divisor := source.Span{1, 10, 13}
	rem_diagnostics: operator_case
	_, rem_found, rem_error := check_binary_wide(artifact, .Rem, one, zero, boolean, {}, {}, {}, divisor, "1", "0", operator_description(), scratch, rem_diagnostics.messages[:], rem_diagnostics.labels[:], rem_diagnostics.text[:])
	testing.expect_value(t, rem_error, Error.None)
	testing.expect_value(t, rem_found, 1)
	testing.expect_value(t, rem_diagnostics.messages[0].primary, divisor)
	testing.expect_value(t, rem_diagnostics.messages[0].message, "Division by zero through '%' not allowed")
	testing.expect(t, reported_zero_divisor(rem_diagnostics.messages[:rem_found]))
	wide_diagnostics: operator_case
	_, wide_found, wide_error := check_binary_wide(artifact, .Quo, one, zero, boolean, {}, {}, {}, divisor, "1", "0", operator_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].primary, divisor)
	testing.expect(t, reported_zero_divisor(wide_diagnostics.messages[:wide_found]))
	testing.expect(t, !reported_zero_divisor(nil))
	unrelated := [?]diagnostic.Message{{code = "SEM009", message = "Different operator error"}}
	testing.expect(t, !reported_zero_divisor(unrelated[:]))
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
operators_shift_failures_locate_at_operands :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	negative := Operand{constant = operator_const(t, artifact, 0, "-1")}
	operator_span := source.Span{1, 9, 11}
	lhs_span := source.Span{1, 7, 8}
	rhs_span := source.Span{1, 12, 14}
	count_diagnostics: operator_case
	_, count_found, count_error := check_binary_wide(artifact, .Shl, one, negative, boolean, operator_span, operator_span, lhs_span, rhs_span, "1", "-1", operator_description(), scratch, count_diagnostics.messages[:], count_diagnostics.labels[:], count_diagnostics.text[:])
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count_found, 1)
	testing.expect_value(t, count_diagnostics.messages[0].message, "Shift amount '-1' cannot be negative")
	testing.expect_value(t, count_diagnostics.messages[0].primary.start, u64(12))
	testing.expect_value(t, count_diagnostics.messages[0].primary.end, u64(14))
	text := Operand{constant = operator_string_const(t, artifact, 0, "a")}
	text_diagnostics: operator_case
	_, text_found, text_error := check_binary_wide(artifact, .Shl, text, one, boolean, operator_span, operator_span, lhs_span, rhs_span, "\"a\"", "1", operator_description(), scratch, text_diagnostics.messages[:], text_diagnostics.labels[:], text_diagnostics.text[:])
	testing.expect_value(t, text_error, Error.None)
	testing.expect_value(t, text_found, 1)
	testing.expect_value(t, text_diagnostics.messages[0].primary.start, u64(7))
	testing.expect_value(t, text_diagnostics.messages[0].primary.end, u64(8))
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
	flipped, _, flip_error := check_unary(artifact, .Complement, full, {}, "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, flip_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, flipped.constant), "255")
	neg := Operand{type = i8, constant = operator_const(t, artifact, i8, "-1")}
	signed_result, _, signed_error := check_binary(artifact, .Bit_And, neg, Operand{type = i8, constant = operator_const(t, artifact, i8, "1")}, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, signed_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, signed_result.constant), "1")
	bare := Operand{constant = operator_const(t, artifact, 0, "5")}
	untyped_diagnostics: operator_case
	_, _, untyped_error := check_unary(artifact, .Complement, bare, {}, "", operator_description(), scratch, untyped_diagnostics.messages[:], untyped_diagnostics.labels[:], untyped_diagnostics.text[:])
	testing.expect_value(t, untyped_error, Error.None)
	testing.expect_value(t, untyped_diagnostics.messages[0].message, "Bitwise not cannot be applied to untyped constants '~5'.")
	tru := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	always, _, always_error := check_unary(artifact, .Complement, tru, {}, "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	testing.expect_value(t, rem_diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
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
	_, _, unsigned_error := check_unary(artifact, .Neg, big, {}, "", operator_description(), scratch, unsigned_diagnostics.messages[:], unsigned_diagnostics.labels[:], unsigned_diagnostics.text[:])
	testing.expect_value(t, unsigned_error, Error.None)
	testing.expect_value(t, unsigned_diagnostics.messages[0].code, "SEM010")
	low := Operand{type = i8, constant = operator_const(t, artifact, i8, "-128")}
	range_diagnostics: operator_case
	_, _, range_error := check_unary(artifact, .Neg, low, {}, "", operator_description(), scratch, range_diagnostics.messages[:], range_diagnostics.labels[:], range_diagnostics.text[:])
	testing.expect_value(t, range_error, Error.None)
	testing.expect_value(t, range_diagnostics.messages[0].code, "SEM009")
	tru := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	flipped, _, flip_error := check_unary(artifact, .Not, tru, {}, "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, flip_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, flipped.constant), "false")
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	not_diagnostics: operator_case
	_, _, not_error := check_unary(artifact, .Not, one, {}, "", operator_description(), scratch, not_diagnostics.messages[:], not_diagnostics.labels[:], not_diagnostics.text[:])
	testing.expect_value(t, not_error, Error.None)
	testing.expect_value(t, not_diagnostics.messages[0].message, "Operator '!' is only allowed on boolean expressions")
	identity, _, identity_error := check_unary(artifact, .Pos, one, {}, "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	_, _, unary_error := check_unary(artifact, .Invalid, one, {}, "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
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
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '+' is only allowed with numeric expressions")
	mixed_diagnostics: operator_case
	_, mixed_found, mixed_error := check_binary(artifact, .Add, tb, ub_true, boolean, {}, "", "", operator_description(), scratch, mixed_diagnostics.messages[:], mixed_diagnostics.labels[:], mixed_diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "Operator '+' is only allowed with numeric expressions")
	naked_diagnostics: operator_case
	_, naked_found, naked_error := check_binary(artifact, .Add, ub_true, ub_true, boolean, {}, "", "", operator_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, "Operator '+' is only allowed with numeric expressions")
	bool_target_diagnostics: operator_case
	_, bool_target_found, bool_target_error := check_binary(artifact, .Add, tb, ui_one, boolean, {}, "", "", operator_description(), scratch, bool_target_diagnostics.messages[:], bool_target_diagnostics.labels[:], bool_target_diagnostics.text[:])
	testing.expect_value(t, bool_target_error, Error.None)
	testing.expect_value(t, bool_target_found, 1)
	testing.expect_value(t, bool_target_diagnostics.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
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
	testing.expect_value(t, bool_target_diagnostics.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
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
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'bool' and 'i32'.")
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
	testing.expect_value(t, both_diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
	left_diagnostics: operator_case
	_, left_found, left_error := check_binary(artifact, .Rem, tb, ui_one, boolean, {}, "", "", operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
	right_diagnostics: operator_case
	_, right_found, right_error := check_binary(artifact, .Rem, ui_one, tb, boolean, {}, "", "", operator_description(), scratch, right_diagnostics.messages[:], right_diagnostics.labels[:], right_diagnostics.text[:])
	testing.expect_value(t, right_error, Error.None)
	testing.expect_value(t, right_found, 1)
	testing.expect_value(t, right_diagnostics.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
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
	wide := source.Span{1, 9, 10}
	point_diagnostics: operator_case
	_, point_found, point_error := check_binary(artifact, .Add, flowing, bang, boolean, wide, "", "", operator_description(), scratch, point_diagnostics.messages[:], point_diagnostics.labels[:], point_diagnostics.text[:])
	testing.expect_value(t, point_error, Error.None)
	testing.expect_value(t, point_found, 1)
	testing.expect_value(t, point_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, point_diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, point_diagnostics.messages[0].primary.end, u64(9))
	trail_diagnostics: operator_case
	_, trail_found, trail_error := check_binary_wide(artifact, .Add, bang, flowing, boolean, wide, source.Span{1, 7, 14}, source.Span{1, 7, 14}, source.Span{1, 7, 14}, "", "", operator_description(), scratch, trail_diagnostics.messages[:], trail_diagnostics.labels[:], trail_diagnostics.text[:])
	testing.expect_value(t, trail_error, Error.None)
	testing.expect_value(t, trail_found, 1)
	testing.expect_value(t, trail_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, trail_diagnostics.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, trail_diagnostics.messages[0].primary.start, u64(7))
	testing.expect_value(t, trail_diagnostics.messages[0].primary.end, u64(14))
	sub_diagnostics: operator_case
	_, sub_found, sub_error := check_binary(artifact, .Sub, foo, bar, boolean, {}, "", "", operator_description(), scratch, sub_diagnostics.messages[:], sub_diagnostics.labels[:], sub_diagnostics.text[:])
	testing.expect_value(t, sub_error, Error.None)
	testing.expect_value(t, sub_found, 1)
	testing.expect_value(t, sub_diagnostics.messages[0].message, "Operator '-' is only allowed with numeric expressions")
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
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
	held, _, held_error := check_binary(artifact, .Eq, foo, typed_word, boolean, {}, "", "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, held.constant), "false")
	clash_diagnostics: operator_case
	_, clash_found, clash_error := check_binary(artifact, .Eq, typed_word, Operand{type = i32}, boolean, {}, "", "", operator_description(), scratch, clash_diagnostics.messages[:], clash_diagnostics.labels[:], clash_diagnostics.text[:])
	testing.expect_value(t, clash_error, Error.None)
	testing.expect_value(t, clash_found, 1)
	testing.expect_value(t, clash_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'string' and 'i32'.")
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
	testing.expect_value(t, both_diagnostics.messages[0].message, "Operator '%' is only allowed with integers")
	naked_diagnostics: operator_case
	_, naked_found, naked_error := check_binary(artifact, .Rem, word, one, boolean, {}, "", "", operator_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, `Cannot convert untyped value '"a"' to 'untyped integer' from 'untyped string'`)
	typed_diagnostics: operator_case
	_, typed_found, typed_error := check_binary(artifact, .Rem, typed_word, one, boolean, {}, "", "", operator_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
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
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	or_diagnostics: operator_case
	_, or_found, or_error := check_binary(artifact, .Bit_Or, first, second, boolean, {}, "", "", operator_description(), scratch, or_diagnostics.messages[:], or_diagnostics.labels[:], or_diagnostics.text[:])
	testing.expect_value(t, or_error, Error.None)
	testing.expect_value(t, or_found, 1)
	testing.expect_value(t, or_diagnostics.messages[0].message, "Operator '|' is only allowed with integers, booleans, or bit sets")
	bool_word_diagnostics: operator_case
	_, bool_word_found, bool_word_error := check_binary(artifact, .Bit_And, tb, first, boolean, {}, "", "", operator_description(), scratch, bool_word_diagnostics.messages[:], bool_word_diagnostics.labels[:], bool_word_diagnostics.text[:])
	testing.expect_value(t, bool_word_error, Error.None)
	testing.expect_value(t, bool_word_found, 1)
	testing.expect_value(t, bool_word_diagnostics.messages[0].message, `Cannot convert '"a"' to 'bool' from 'untyped string', got "a"`)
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
	testing.expect_value(t, logical_diagnostics.messages[0].message, "Operator '&&' is only allowed with boolean expressions")
	mixed_diagnostics: operator_case
	_, mixed_found, mixed_error := check_binary(artifact, .And, tb, one, boolean, {}, "", "", operator_description(), scratch, mixed_diagnostics.messages[:], mixed_diagnostics.labels[:], mixed_diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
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
	_, bang_found, bang_error := check_unary(artifact, .Not, word, {}, "", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, bang_error, Error.None)
	testing.expect_value(t, bang_found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '!' is only allowed on boolean expressions")
	flip_diagnostics: operator_case
	_, flip_found, flip_error := check_unary(artifact, .Complement, word, {}, "", operator_description(), scratch, flip_diagnostics.messages[:], flip_diagnostics.labels[:], flip_diagnostics.text[:])
	testing.expect_value(t, flip_error, Error.None)
	testing.expect_value(t, flip_found, 1)
	testing.expect_value(t, flip_diagnostics.messages[0].message, `Bitwise not cannot be applied to untyped constants '~"a"'.`)
	neg_diagnostics: operator_case
	_, neg_found, neg_error := check_unary(artifact, .Neg, word, {}, "", operator_description(), scratch, neg_diagnostics.messages[:], neg_diagnostics.labels[:], neg_diagnostics.text[:])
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
operators_binary_untyped_converts_left :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	word := Operand{constant = operator_string_const(t, artifact, 0, "s")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Add, one, word, boolean, source.Span{1, 5, 6}, "1", `"s"`, operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'untyped string' from 'untyped integer'")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(6))
	reverse_diagnostics: operator_case
	_, reverse_found, reverse_error := check_binary(artifact, .Eq, word, one, boolean, source.Span{1, 5, 8}, `"s"`, "1", operator_description(), scratch, reverse_diagnostics.messages[:], reverse_diagnostics.labels[:], reverse_diagnostics.text[:])
	testing.expect_value(t, reverse_error, Error.None)
	testing.expect_value(t, reverse_found, 1)
	testing.expect_value(t, reverse_diagnostics.messages[0].message, `Cannot convert untyped value '"s"' to 'untyped integer' from 'untyped string'`)
	testing.expect_value(t, reverse_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, reverse_diagnostics.messages[0].primary.end, u64(8))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_binary_typed_goal_reports_converting_side :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	if boolean == 0 || string_type == 0 {
		return
	}
	typed_word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "s")}
	seven := Operand{constant = operator_const(t, artifact, 0, "7")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Add, typed_word, seven, boolean, source.Span{1, 9, 10}, "s", "7", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '7' to 'string' from 'untyped integer', got 7")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(10))
	mirror_diagnostics: operator_case
	_, mirror_found, mirror_error := check_binary(artifact, .Eq, seven, typed_word, boolean, source.Span{1, 5, 6}, "7", "s", operator_description(), scratch, mirror_diagnostics.messages[:], mirror_diagnostics.labels[:], mirror_diagnostics.text[:])
	testing.expect_value(t, mirror_error, Error.None)
	testing.expect_value(t, mirror_found, 1)
	testing.expect_value(t, mirror_diagnostics.messages[0].message, "Cannot convert '7' to 'string' from 'untyped integer', got 7")
	testing.expect_value(t, mirror_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, mirror_diagnostics.messages[0].primary.end, u64(6))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_bitwise_exactly_one_string_converts :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	if boolean == 0 || string_type == 0 {
		return
	}
	typed_word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "s")}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	left_diagnostics: operator_case
	_, left_found, left_error := check_binary(artifact, .Bit_And, one, typed_word, boolean, source.Span{1, 5, 6}, "1", "s", operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
	testing.expect_value(t, left_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, left_diagnostics.messages[0].primary.end, u64(6))
	right_diagnostics: operator_case
	_, right_found, right_error := check_binary(artifact, .Bit_And, typed_word, one, boolean, source.Span{1, 9, 10}, "s", "1", operator_description(), scratch, right_diagnostics.messages[:], right_diagnostics.labels[:], right_diagnostics.text[:])
	testing.expect_value(t, right_error, Error.None)
	testing.expect_value(t, right_found, 1)
	testing.expect_value(t, right_diagnostics.messages[0].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
	testing.expect_value(t, right_diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, right_diagnostics.messages[0].primary.end, u64(10))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_bool_mixed_converts_untyped_side :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || i32 == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	ub_true := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	ti_one := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	left_diagnostics: operator_case
	_, left_found, left_error := check_binary(artifact, .Add, one, ub_true, boolean, source.Span{1, 5, 6}, "1", "true", operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'untyped bool' from 'untyped integer'")
	testing.expect_value(t, left_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, left_diagnostics.messages[0].primary.end, u64(6))
	int_goal_diagnostics: operator_case
	_, int_goal_found, int_goal_error := check_binary(artifact, .Add, ub_true, ti_one, boolean, source.Span{1, 5, 9}, "true", "1", operator_description(), scratch, int_goal_diagnostics.messages[:], int_goal_diagnostics.labels[:], int_goal_diagnostics.text[:])
	testing.expect_value(t, int_goal_error, Error.None)
	testing.expect_value(t, int_goal_found, 1)
	testing.expect_value(t, int_goal_diagnostics.messages[0].message, "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'")
	testing.expect_value(t, int_goal_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, int_goal_diagnostics.messages[0].primary.end, u64(9))
	bool_goal_diagnostics: operator_case
	_, bool_goal_found, bool_goal_error := check_binary(artifact, .Add, one, tb, boolean, source.Span{1, 5, 6}, "1", "b", operator_description(), scratch, bool_goal_diagnostics.messages[:], bool_goal_diagnostics.labels[:], bool_goal_diagnostics.text[:])
	testing.expect_value(t, bool_goal_error, Error.None)
	testing.expect_value(t, bool_goal_found, 1)
	testing.expect_value(t, bool_goal_diagnostics.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
	testing.expect_value(t, bool_goal_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, bool_goal_diagnostics.messages[0].primary.end, u64(6))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_binary_int_overflow_reports_bound :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	u8 := operator_int(t, artifact, false, 8)
	if boolean == 0 || u8 == 0 {
		return
	}
	one := Operand{type = u8, constant = operator_const(t, artifact, u8, "1")}
	big := Operand{constant = operator_const(t, artifact, 0, "300")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Add, one, big, boolean, source.Span{1, 9, 12}, "x", "300", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 1)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(12))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_binary_unsigned_negative_suggests :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	u8 := operator_int(t, artifact, false, 8)
	if boolean == 0 || u8 == 0 {
		return
	}
	one := Operand{type = u8, constant = operator_const(t, artifact, u8, "1")}
	neg := Operand{constant = operator_const(t, artifact, 0, "-1")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Add, one, neg, boolean, source.Span{1, 9, 13}, "x", "-(1)", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '-1' from '-(1)' to 'u8' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 2)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tA negative value cannot be represented by the unsigned integer type 'u8'")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\tSuggestion: ~u8(0)")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(13))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_binary_fraction_truncates :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i8 := operator_int(t, artifact, true, 8)
	if boolean == 0 || i8 == 0 {
		return
	}
	one := Operand{type = i8, constant = operator_const(t, artifact, i8, "1")}
	three_halves, _ := artifact_constant_rational(artifact, 0, "3/2")
	frac := Operand{constant = three_halves}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Add, one, frac, boolean, source.Span{1, 9, 12}, "x", "1.5", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "'1.5' truncated to 'i8', got 3.0/2")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(12))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_binary_float_overflow_stays_head_only :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	f16, _ := artifact_float(artifact, 16)
	if boolean == 0 || f16 == 0 {
		return
	}
	one := Operand{type = f16, constant = operator_const(t, artifact, f16, "1")}
	huge := Operand{constant = operator_const(t, artifact, 0, "100000")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Add, one, huge, boolean, source.Span{1, 9, 15}, "f", "100000", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert numeric value '100000' from '100000' to 'f16' from 'untyped integer'")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 0)
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(15))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_mismatch_names_domains :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || string_type == 0 || i32 == 0 {
		return
	}
	typed_word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "s")}
	ti := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Eq, typed_word, ti, boolean, source.Span{1, 5, 6}, "s", "x", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'string' and 'i32'.")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(6))
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	ordered_diagnostics: operator_case
	_, ordered_found, ordered_error := check_binary(artifact, .Lt, tb, ti, boolean, source.Span{1, 5, 6}, "b", "x", operator_description(), scratch, ordered_diagnostics.messages[:], ordered_diagnostics.labels[:], ordered_diagnostics.text[:])
	testing.expect_value(t, ordered_error, Error.None)
	testing.expect_value(t, ordered_found, 1)
	testing.expect_value(t, ordered_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'bool' and 'i32'.")
	testing.expect_value(t, ordered_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, ordered_diagnostics.messages[0].primary.end, u64(6))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_ordered_bool_names_operator :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	if boolean == 0 {
		return
	}
	ub_true := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	ub_false := Operand{constant = operator_bool_const(t, artifact, 0, false)}
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Gt, ub_true, ub_false, boolean, source.Span{1, 5, 9}, "true", "false", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot compare expression. Operator '>' not defined between the types 'untyped bool' and 'untyped bool'.")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(9))
	mixed_diagnostics: operator_case
	_, mixed_found, mixed_error := check_binary(artifact, .Lt, tb, ub_true, boolean, source.Span{1, 5, 6}, "b", "true", operator_description(), scratch, mixed_diagnostics.messages[:], mixed_diagnostics.labels[:], mixed_diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'bool' and 'bool'.")
	testing.expect_value(t, mixed_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, mixed_diagnostics.messages[0].primary.end, u64(6))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_binary_mismatch_names_expression :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	string_type := operator_string(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	if boolean == 0 || string_type == 0 || i32 == 0 {
		return
	}
	typed_word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "s")}
	ti := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	diagnostics: operator_case
	_, found, check_error := check_binary(artifact, .Rem, typed_word, ti, boolean, source.Span{1, 7, 8}, "s", "x", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Mismatched types in binary expression 's % x' : 'string' vs 'i32'")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(7))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(7))
	tb := Operand{type = boolean, constant = operator_bool_const(t, artifact, boolean, true)}
	paren_diagnostics: operator_case
	_, paren_found, paren_error := check_binary(artifact, .Add, tb, ti, boolean, source.Span{1, 9, 10}, "(b)", "(x)", operator_description(), scratch, paren_diagnostics.messages[:], paren_diagnostics.labels[:], paren_diagnostics.text[:])
	testing.expect_value(t, paren_error, Error.None)
	testing.expect_value(t, paren_found, 1)
	testing.expect_value(t, paren_diagnostics.messages[0].message, "Mismatched types in binary expression '(b) + (x)' : 'bool' vs 'i32'")
	testing.expect_value(t, paren_diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, paren_diagnostics.messages[0].primary.end, u64(9))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_not_integer_suggests :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	five := Operand{constant = operator_const(t, artifact, 0, "5")}
	diagnostics: operator_case
	_, found, check_error := check_unary(artifact, .Not, five, source.Span{1, 5, 6}, "5", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Operator '!' is only allowed on boolean expressions")
	testing.expect_value(t, len(diagnostics.messages[0].notes), 3)
	testing.expect_value(t, diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean to do one of the following?")
	testing.expect_value(t, diagnostics.messages[0].notes[1], "\t\t'5 == 0'?")
	testing.expect_value(t, diagnostics.messages[0].notes[2], "\t\tUse of the bitwise not operator '~'?")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(6))
	word := Operand{constant = operator_string_const(t, artifact, 0, "s")}
	plain_diagnostics: operator_case
	_, plain_found, plain_error := check_unary(artifact, .Not, word, source.Span{1, 5, 6}, `"s"`, operator_description(), scratch, plain_diagnostics.messages[:], plain_diagnostics.labels[:], plain_diagnostics.text[:])
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain_found, 1)
	testing.expect_value(t, plain_diagnostics.messages[0].message, "Operator '!' is only allowed on boolean expressions")
	testing.expect_value(t, len(plain_diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_aggregate_goal_names_nominal :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	fields, _ := artifact_scope(artifact, root, .Block)
	made, made_error := artifact_struct(artifact, fields)
	base, _ := artifact_integer(artifact, true, 0)
	fields_enum, _ := artifact_scope(artifact, root, .Block)
	enumeration, enum_error := artifact_enum(artifact, fields_enum, base)
	slice, slice_error := artifact_slice(artifact, i32)
	if root == 0 || boolean == 0 || i32 == 0 || made_error != .None || made == 0 || fields == 0 || enum_error != .None || enumeration == 0 || slice_error != .None || slice == 0 {
		return
	}
	named, named_error := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	enum_named, enum_named_error := artifact_symbol(artifact, "E", root, .Type_Name, enumeration, false, {})
	if named_error != .None || named == 0 || enum_named_error != .None || enum_named == 0 {
		return
	}
	struct_side := Operand{type = made}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	diagnostics: operator_case
	_, found, check_error := check_binary_wide(artifact, .Add, struct_side, one, boolean, source.Span{1, 5, 8}, source.Span{1, 5, 8}, source.Span{1, 5, 6}, source.Span{1, 7, 8}, "s", "1", operator_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(7))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(8))
	enum_side := Operand{type = enumeration}
	enum_diagnostics: operator_case
	_, enum_found, enum_check_error := check_binary_wide(artifact, .Add, enum_side, one, boolean, source.Span{1, 5, 8}, source.Span{1, 5, 8}, source.Span{1, 5, 6}, source.Span{1, 7, 8}, "e", "1", operator_description(), scratch, enum_diagnostics.messages[:], enum_diagnostics.labels[:], enum_diagnostics.text[:])
	testing.expect_value(t, enum_check_error, Error.None)
	testing.expect_value(t, enum_found, 1)
	testing.expect_value(t, enum_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'E' from 'untyped integer'")
	slice_side := Operand{type = slice}
	ti := Operand{type = i32, constant = operator_const(t, artifact, i32, "1")}
	pair_diagnostics: operator_case
	_, pair_found, pair_error := check_binary_wide(artifact, .Add, slice_side, ti, boolean, source.Span{1, 7, 8}, source.Span{1, 5, 10}, source.Span{1, 5, 6}, source.Span{1, 9, 10}, "s", "i", operator_description(), scratch, pair_diagnostics.messages[:], pair_diagnostics.labels[:], pair_diagnostics.text[:])
	testing.expect_value(t, pair_error, Error.None)
	testing.expect_value(t, pair_found, 1)
	testing.expect_value(t, pair_diagnostics.messages[0].message, "Mismatched types in binary expression 's + i' : '[]i32' vs 'i32'")
	testing.expect_value(t, pair_diagnostics.messages[0].primary.start, u64(7))
	testing.expect_value(t, pair_diagnostics.messages[0].primary.end, u64(7))
	tb := Operand{type = boolean}
	compare_diagnostics: operator_case
	_, compare_found, compare_error := check_binary_wide(artifact, .Eq, struct_side, tb, boolean, source.Span{1, 7, 9}, source.Span{1, 5, 10}, source.Span{1, 5, 6}, source.Span{1, 9, 10}, "s", "b", operator_description(), scratch, compare_diagnostics.messages[:], compare_diagnostics.labels[:], compare_diagnostics.text[:])
	testing.expect_value(t, compare_error, Error.None)
	testing.expect_value(t, compare_found, 1)
	testing.expect_value(t, compare_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'S' and 'bool'.")
	testing.expect_value(t, compare_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, compare_diagnostics.messages[0].primary.end, u64(10))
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

@(test)
members_render_scalar_spellings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	uint_type := operator_int(t, artifact, false, 0)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	f32, float_error := artifact_float(artifact, 32)
	text := operator_string(t, artifact)
	if int_type == 0 || uint_type == 0 || i32 == 0 || boolean == 0 || text == 0 {
		return
	}
	if !testing.expect_value(t, float_error, Error.None) {
		return
	}
	spelling, ok := render_member_type(artifact, int_type, operator_description(), scratch)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, spelling, "int")
	unsigned, unsigned_ok := render_member_type(artifact, uint_type, operator_description(), scratch)
	testing.expect_value(t, unsigned_ok, true)
	testing.expect_value(t, unsigned, "uint")
	narrow, narrow_ok := render_member_type(artifact, i32, operator_description(), scratch)
	testing.expect_value(t, narrow_ok, true)
	testing.expect_value(t, narrow, "i32")
	flag, flag_ok := render_member_type(artifact, boolean, operator_description(), scratch)
	testing.expect_value(t, flag_ok, true)
	testing.expect_value(t, flag, "bool")
	fraction, fraction_ok := render_member_type(artifact, f32, operator_description(), scratch)
	testing.expect_value(t, fraction_ok, true)
	testing.expect_value(t, fraction, "f32")
	word, word_ok := render_member_type(artifact, text, operator_description(), scratch)
	testing.expect_value(t, word_ok, true)
	testing.expect_value(t, word, "string")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
members_render_composite_spellings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	text := operator_string(t, artifact)
	if i32 == 0 || text == 0 {
		return
	}
	pair, pair_error := artifact_array(artifact, i32, 2)
	items, items_error := artifact_slice(artifact, i32)
	link, link_error := artifact_pointer(artifact, i32)
	dlink, dlink_error := artifact_pointer(artifact, link)
	table, table_error := artifact_map(artifact, text, i32)
	if !testing.expect_value(t, pair_error, Error.None) ||
		!testing.expect_value(t, items_error, Error.None) ||
		!testing.expect_value(t, link_error, Error.None) ||
		!testing.expect_value(t, dlink_error, Error.None) ||
		!testing.expect_value(t, table_error, Error.None) {
		return
	}
	arrayed, arrayed_ok := render_member_type(artifact, pair, operator_description(), scratch)
	testing.expect_value(t, arrayed_ok, true)
	testing.expect_value(t, arrayed, "[2]i32")
	sliced, sliced_ok := render_member_type(artifact, items, operator_description(), scratch)
	testing.expect_value(t, sliced_ok, true)
	testing.expect_value(t, sliced, "[]i32")
	pointed, pointed_ok := render_member_type(artifact, link, operator_description(), scratch)
	testing.expect_value(t, pointed_ok, true)
	testing.expect_value(t, pointed, "^i32")
	doubled, doubled_ok := render_member_type(artifact, dlink, operator_description(), scratch)
	testing.expect_value(t, doubled_ok, true)
	testing.expect_value(t, doubled, "^^i32")
	mapped, mapped_ok := render_member_type(artifact, table, operator_description(), scratch)
	testing.expect_value(t, mapped_ok, true)
	testing.expect_value(t, mapped, "map[string]i32")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
members_render_nominal_spellings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	i32 := operator_int(t, artifact, true, 32)
	if root == 0 || i32 == 0 {
		return
	}
	fields, _ := artifact_scope(artifact, root, .Block)
	made, made_error := artifact_struct(artifact, fields)
	if !testing.expect_value(t, made_error, Error.None) || made == 0 || fields == 0 {
		return
	}
	named, named_error := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	if !testing.expect_value(t, named_error, Error.None) || named == 0 {
		return
	}
	mark, mark_error := artifact_distinct(artifact, i32)
	if !testing.expect_value(t, mark_error, Error.None) || mark == 0 {
		return
	}
	mark_name, mark_name_error := artifact_symbol(artifact, "D", root, .Type_Name, mark, false, {})
	if !testing.expect_value(t, mark_name_error, Error.None) || mark_name == 0 {
		return
	}
	alias, alias_error := artifact_alias(artifact, i32)
	second, second_error := artifact_alias(artifact, made)
	if !testing.expect_value(t, alias_error, Error.None) ||
		!testing.expect_value(t, second_error, Error.None) || alias == 0 || second == 0 {
		return
	}
	structured, structured_ok := render_member_type(artifact, made, operator_description(), scratch)
	testing.expect_value(t, structured_ok, true)
	testing.expect_value(t, structured, "S")
	marked, marked_ok := render_member_type(artifact, mark, operator_description(), scratch)
	testing.expect_value(t, marked_ok, true)
	testing.expect_value(t, marked, "D")
	aliased, aliased_ok := render_member_type(artifact, alias, operator_description(), scratch)
	testing.expect_value(t, aliased_ok, true)
	testing.expect_value(t, aliased, "i32")
	renamed, renamed_ok := render_member_type(artifact, second, operator_description(), scratch)
	testing.expect_value(t, renamed_ok, true)
	testing.expect_value(t, renamed, "S")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
members_prefer_definition_spelling :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	if root == 0 {
		return
	}
	fields, _ := artifact_scope(artifact, root, .Block)
	made, made_error := artifact_struct(artifact, fields)
	if !testing.expect_value(t, made_error, Error.None) || made == 0 || fields == 0 {
		return
	}
	// An alias declared before its nominal still renders the definition.
	first, first_error := artifact_symbol(artifact, "A", root, .Type_Name, made, false, {})
	if !testing.expect_value(t, first_error, Error.None) || first == 0 {
		return
	}
	testing.expect_value(t, artifact_mark_symbol_alias(artifact, first), Error.None)
	named, named_error := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	if !testing.expect_value(t, named_error, Error.None) || named == 0 {
		return
	}
	defined, defined_ok := render_member_type(artifact, made, operator_description(), scratch)
	testing.expect_value(t, defined_ok, true)
	testing.expect_value(t, defined, "S")
	// Marking the definition too keeps the first-match legacy shape.
	testing.expect_value(t, artifact_mark_symbol_alias(artifact, named), Error.None)
	legacy, legacy_ok := render_member_type(artifact, made, operator_description(), scratch)
	testing.expect_value(t, legacy_ok, true)
	testing.expect_value(t, legacy, "A")
	testing.expect_value(t, artifact_mark_symbol_alias(artifact, 999), Error.Invalid_Symbol)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
members_render_union_spelling :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	i32 := operator_int(t, artifact, true, 32)
	text := operator_string(t, artifact)
	if root == 0 || i32 == 0 || text == 0 {
		return
	}
	members, _ := artifact_scope(artifact, root, .Block)
	first, first_error := artifact_symbol(artifact, "a", members, .Variable, i32, false, {})
	second, second_error := artifact_symbol(artifact, "b", members, .Variable, text, false, {})
	made, made_error := artifact_union(artifact, members)
	if !testing.expect_value(t, first_error, Error.None) ||
		!testing.expect_value(t, second_error, Error.None) ||
		!testing.expect_value(t, made_error, Error.None) || first == 0 || second == 0 || made == 0 {
		return
	}
	spelling, ok := render_member_type(artifact, made, operator_description(), scratch)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, spelling, "union {i32, string}")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
members_reject_unrenderable_spellings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	add := call_proc(t, artifact, {"a"}, {i32}, {}, i32)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	anon, anon_error := artifact_struct(artifact, fields)
	if i32 == 0 || add == 0 {
		return
	}
	if !testing.expect_value(t, anon_error, Error.None) || anon == 0 {
		return
	}
	proc_text, proc_ok := render_member_type(artifact, add, operator_description(), scratch)
	testing.expect_value(t, proc_ok, true)
	testing.expect_value(t, proc_text, "proc(i32) -> i32")
	empty, empty_error := artifact_type(artifact, .Void)
	if !testing.expect_value(t, empty_error, Error.None) {
		return
	}
	_, void_ok := render_member_type(artifact, empty, operator_description(), scratch)
	testing.expect_value(t, void_ok, false)
	_, zero_ok := render_member_type(artifact, 0, operator_description(), scratch)
	testing.expect_value(t, zero_ok, false)
	rendered_anon, rendered_anon_ok := render_member_type(artifact, anon, operator_description(), scratch)
	testing.expect_value(t, rendered_anon_ok, true)
	testing.expect_value(t, rendered_anon, "struct {}")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
renders_multi_pointer_member :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	if i32 == 0 {
		return
	}
	multi, multi_error := artifact_multi_pointer(artifact, i32)
	if !testing.expect_value(t, multi_error, Error.None) || multi == 0 {
		return
	}
	rendered, rendered_ok := render_member_type(artifact, multi, operator_description(), scratch)
	testing.expect_value(t, rendered_ok, true)
	testing.expect_value(t, rendered, "[^]i32")
	same, _ := types_equal(artifact, multi, multi)
	testing.expect(t, same, "a multi-pointer always equals itself")
	twin, _ := artifact_multi_pointer(artifact, i32)
	equal, _ := types_equal(artifact, multi, twin)
	testing.expect(t, equal, "multi-pointers over the same element compare equal")
	link, _ := artifact_pointer(artifact, i32)
	different, _ := types_equal(artifact, multi, link)
	testing.expect(t, !different, "multi-pointers never equal plain pointers")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
renders_deref_type_names :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	text := operator_string(t, artifact)
	if i32 == 0 || text == 0 {
		return
	}
	root, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, root, .Block)
	first, first_error := artifact_symbol(artifact, "a", members, .Variable, i32, false, {})
	second, second_error := artifact_symbol(artifact, "b", members, .Variable, text, false, {})
	made, made_error := artifact_union(artifact, members)
	if !testing.expect_value(t, first_error, Error.None) ||
		!testing.expect_value(t, second_error, Error.None) ||
		!testing.expect_value(t, made_error, Error.None) || first == 0 || second == 0 || made == 0 {
		return
	}
	expanded, expanded_ok := render_deref_type(artifact, made, operator_description(), scratch)
	testing.expect_value(t, expanded_ok, true)
	testing.expect_value(t, expanded, "union {i32, string}")
	named, named_error := artifact_symbol(artifact, "U", root, .Type_Name, made, false, {})
	if !testing.expect_value(t, named_error, Error.None) || named == 0 {
		return
	}
	kept, kept_ok := render_deref_type(artifact, made, operator_description(), scratch)
	testing.expect_value(t, kept_ok, true)
	testing.expect_value(t, kept, "U")
	take := call_proc(t, artifact, {"x"}, {i32}, {}, i32)
	if take == 0 {
		return
	}
	signed, signed_ok := render_deref_type(artifact, take, operator_description(), scratch)
	testing.expect_value(t, signed_ok, true)
	testing.expect_value(t, signed, "proc(i32) -> i32")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
renders_deref_bit_set_element :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	kind := aggregate_enum_fixture(t, artifact, "0", "1")
	if kind == 0 {
		return
	}
	root, _ := artifact_scope(artifact, 0, .Package)
	named, named_error := artifact_symbol(artifact, "Color_Kind", root, .Type_Name, kind, false, {})
	if !testing.expect_value(t, named_error, Error.None) || named == 0 {
		return
	}
	made, made_error := artifact_bit_set(artifact, kind, 0, 0, 0, false, operator_description(), scratch)
	if !testing.expect_value(t, made_error, Error.None) || made == 0 {
		return
	}
	rendered, rendered_ok := render_deref_type(artifact, made, operator_description(), scratch)
	testing.expect_value(t, rendered_ok, true)
	testing.expect_value(t, rendered, "bit_set[Color_Kind]")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_same_aggregate :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	text := operator_string(t, artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	link, link_error := artifact_pointer(artifact, i32)
	items, items_error := artifact_slice(artifact, i32)
	table, table_error := artifact_map(artifact, text, i32)
	made, made_error := artifact_struct(artifact, fields)
	tagged, tagged_error := artifact_union(artifact, fields)
	routine, routine_make_error := artifact_proc(artifact, params, results, "odin")
	pair, pair_error := artifact_array(artifact, i32, 2)
	made_distinct, made_distinct_error := artifact_distinct(artifact, i32)
	slice_distinct, slice_distinct_error := artifact_distinct(artifact, items)
	if i32 == 0 || boolean == 0 || text == 0 || root == 0 || fields == 0 || params == 0 || results == 0 {
		return
	}
	if !testing.expect_value(t, link_error, Error.None) || link == 0 {
		return
	}
	if !testing.expect_value(t, items_error, Error.None) || items == 0 {
		return
	}
	if !testing.expect_value(t, table_error, Error.None) || table == 0 {
		return
	}
	if !testing.expect_value(t, made_error, Error.None) || made == 0 {
		return
	}
	if !testing.expect_value(t, tagged_error, Error.None) || tagged == 0 {
		return
	}
	if !testing.expect_value(t, routine_make_error, Error.None) || routine == 0 {
		return
	}
	if !testing.expect_value(t, pair_error, Error.None) || pair == 0 {
		return
	}
	if !testing.expect_value(t, made_distinct_error, Error.None) || made_distinct == 0 {
		return
	}
	if !testing.expect_value(t, slice_distinct_error, Error.None) || slice_distinct == 0 {
		return
	}
	named_struct, named_struct_error := artifact_symbol(artifact, "S", root, .Type_Name, made, false, {})
	if !testing.expect_value(t, named_struct_error, Error.None) || named_struct == 0 {
		return
	}
	named_union, named_union_error := artifact_symbol(artifact, "Value", root, .Type_Name, tagged, false, {})
	if !testing.expect_value(t, named_union_error, Error.None) || named_union == 0 {
		return
	}
	named_proc, named_proc_error := artifact_symbol(artifact, "P", root, .Type_Name, routine, false, {})
	if !testing.expect_value(t, named_proc_error, Error.None) || named_proc == 0 {
		return
	}
	named_slice, named_slice_error := artifact_symbol(artifact, "D", root, .Type_Name, slice_distinct, false, {})
	if !testing.expect_value(t, named_slice_error, Error.None) || named_slice == 0 {
		return
	}
	whole := source.Span{1, 5, 11}
	live_span := source.Span{1, 5, 6}
	other_span := source.Span{1, 10, 11}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, whole, live_span, other_span: source.Span, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, whole, whole, live_span, other_span, "v", "w", operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	// Pointers order cleanly with no folding.
	pointer_diagnostics: operator_case
	pointer_result, pointer_found, pointer_error := binary(artifact, .Lt, {type = link}, {type = link}, boolean, whole, live_span, other_span, &pointer_diagnostics)
	testing.expect_value(t, pointer_error, Error.None)
	testing.expect_value(t, pointer_found, 0)
	testing.expect_value(t, pointer_result.type, boolean)
	testing.expect_value(t, pointer_result.constant, Constant_ID(0))
	// Slices and maps are never simply comparable, under
	// equality and order alike.
	slice_diagnostics: operator_case
	_, slice_found, slice_error := binary(artifact, .Eq, {type = items}, {type = items}, boolean, whole, live_span, other_span, &slice_diagnostics)
	testing.expect_value(t, slice_error, Error.None)
	testing.expect_value(t, slice_found, 1)
	testing.expect_value(t, slice_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, slice_diagnostics.messages[0].message, "Cannot compare expression. Type '[]i32' is not simply comparable, so operator '==' is not defined for it.")
	testing.expect_value(t, slice_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, slice_diagnostics.messages[0].primary.end, u64(11))
	slice_ordered_diagnostics: operator_case
	_, slice_ordered_found, slice_ordered_error := binary(artifact, .Lt, {type = items}, {type = items}, boolean, whole, live_span, other_span, &slice_ordered_diagnostics)
	testing.expect_value(t, slice_ordered_error, Error.None)
	testing.expect_value(t, slice_ordered_found, 1)
	testing.expect_value(t, slice_ordered_diagnostics.messages[0].message, "Cannot compare expression. Type '[]i32' is not simply comparable, so operator '<' is not defined for it.")
	map_diagnostics: operator_case
	_, map_found, map_error := binary(artifact, .Ne, {type = table}, {type = table}, boolean, whole, live_span, other_span, &map_diagnostics)
	testing.expect_value(t, map_error, Error.None)
	testing.expect_value(t, map_found, 1)
	testing.expect_value(t, map_diagnostics.messages[0].message, "Cannot compare expression. Type 'map[string]i32' is not simply comparable, so operator '!=' is not defined for it.")
	// Distinct slices name the declared type.
	distinct_slice_diagnostics: operator_case
	_, distinct_slice_found, distinct_slice_error := binary(artifact, .Eq, {type = slice_distinct}, {type = slice_distinct}, boolean, whole, live_span, other_span, &distinct_slice_diagnostics)
	testing.expect_value(t, distinct_slice_error, Error.None)
	testing.expect_value(t, distinct_slice_found, 1)
	testing.expect_value(t, distinct_slice_diagnostics.messages[0].message, "Cannot compare expression. Type 'D' is not simply comparable, so operator '==' is not defined for it.")
	// Structs, unions, procedures, and arrays take the pairwise
	// ordered shape with nominal names.
	struct_diagnostics: operator_case
	_, struct_found, struct_error := binary(artifact, .Lt, {type = made}, {type = made}, boolean, whole, live_span, other_span, &struct_diagnostics)
	testing.expect_value(t, struct_error, Error.None)
	testing.expect_value(t, struct_found, 1)
	testing.expect_value(t, struct_diagnostics.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'S' and 'S'.")
	testing.expect_value(t, struct_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, struct_diagnostics.messages[0].primary.end, u64(11))
	union_diagnostics: operator_case
	_, union_found, union_error := binary(artifact, .Le, {type = tagged}, {type = tagged}, boolean, whole, live_span, other_span, &union_diagnostics)
	testing.expect_value(t, union_error, Error.None)
	testing.expect_value(t, union_found, 1)
	testing.expect_value(t, union_diagnostics.messages[0].message, "Cannot compare expression. Operator '<=' not defined between the types 'Value' and 'Value'.")
	routine_diagnostics: operator_case
	_, routine_found, routine_error := binary(artifact, .Gt, {type = routine}, {type = routine}, boolean, whole, live_span, other_span, &routine_diagnostics)
	testing.expect_value(t, routine_error, Error.None)
	testing.expect_value(t, routine_found, 1)
	testing.expect_value(t, routine_diagnostics.messages[0].message, "Cannot compare expression. Operator '>' not defined between the types 'P' and 'P'.")
	array_diagnostics: operator_case
	_, array_found, array_error := binary(artifact, .Lt, {type = pair}, {type = pair}, boolean, whole, live_span, other_span, &array_diagnostics)
	testing.expect_value(t, array_error, Error.None)
	testing.expect_value(t, array_found, 1)
	testing.expect_value(t, array_diagnostics.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types '[2]i32' and '[2]i32'.")
	// Integer-base distinct values order like their base,
	// folding only when both sides carry text.
	one := operator_const(t, artifact, made_distinct, "1")
	two := operator_const(t, artifact, made_distinct, "2")
	fold_diagnostics: operator_case
	fold_result, fold_found, fold_error := binary(artifact, .Lt, {type = made_distinct, constant = one}, {type = made_distinct, constant = two}, boolean, whole, live_span, other_span, &fold_diagnostics)
	testing.expect_value(t, fold_error, Error.None)
	testing.expect_value(t, fold_found, 0)
	testing.expect_value(t, fold_result.type, boolean)
	testing.expect(t, fold_result.constant != 0, "distinct comparison must fold constant sides")
	if fold_result.constant != 0 {
		testing.expect_value(t, operator_text(t, artifact, fold_result.constant), "true")
	}
	plain_diagnostics: operator_case
	plain_result, plain_found, plain_error := binary(artifact, .Ge, {type = made_distinct}, {type = made_distinct}, boolean, whole, live_span, other_span, &plain_diagnostics)
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain_found, 0)
	testing.expect_value(t, plain_result.type, boolean)
	testing.expect_value(t, plain_result.constant, Constant_ID(0))
	// Mixed aggregate types keep the legacy mismatch.
	mixed_items, mixed_items_error := artifact_slice(artifact, text)
	testing.expect_value(t, mixed_items_error, Error.None)
	if mixed_items == 0 {
		return
	}
	mixed_diagnostics: operator_case
	_, mixed_found, mixed_error := binary(artifact, .Eq, {type = items}, {type = mixed_items}, boolean, whole, live_span, other_span, &mixed_diagnostics)
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types '[]i32' and '[]string'.")
	// Plain numerics still fold through the numeric path.
	three := operator_const(t, artifact, i32, "3")
	four := operator_const(t, artifact, i32, "4")
	numeric_diagnostics: operator_case
	numeric_result, numeric_found, numeric_error := binary(artifact, .Lt, {type = i32, constant = three}, {type = i32, constant = four}, boolean, whole, live_span, other_span, &numeric_diagnostics)
	testing.expect_value(t, numeric_error, Error.None)
	testing.expect_value(t, numeric_found, 0)
	testing.expect_value(t, operator_text(t, artifact, numeric_result.constant), "true")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_bit_set :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	root, _ := artifact_scope(artifact, 0, .Package)
	enumeration := operator_enum(t, artifact, "0", "2")
	flag_set, flag_set_error := artifact_bit_set(artifact, enumeration, 0, 0, 0, false, operator_description(), scratch)
	other_enum := operator_enum(t, artifact, "0", "1")
	other_set, other_set_error := artifact_bit_set(artifact, other_enum, 0, 0, 0, false, operator_description(), scratch)
	if boolean == 0 || i32 == 0 || root == 0 || enumeration == 0 || other_enum == 0 {
		return
	}
	if !testing.expect_value(t, flag_set_error, Error.None) || flag_set == 0 {
		return
	}
	if !testing.expect_value(t, other_set_error, Error.None) || other_set == 0 {
		return
	}
	named, named_error := artifact_symbol(artifact, "E", root, .Type_Name, enumeration, false, {})
	if !testing.expect_value(t, named_error, Error.None) || named == 0 {
		return
	}
	other_named, other_named_error := artifact_symbol(artifact, "F", root, .Type_Name, other_enum, false, {})
	if !testing.expect_value(t, other_named_error, Error.None) || other_named == 0 {
		return
	}
	whole := source.Span{1, 5, 11}
	set_span := source.Span{1, 5, 6}
	lit_span := source.Span{1, 10, 11}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, whole, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, whole, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	// Untyped integers convert toward the structural goal at
	// the literal span.
	int_diagnostics: operator_case
	_, int_found, int_error := binary(artifact, .Eq, {type = flag_set}, one, boolean, whole, set_span, lit_span, "b", "1", &int_diagnostics)
	testing.expect_value(t, int_error, Error.None)
	testing.expect_value(t, int_found, 1)
	testing.expect_value(t, int_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, int_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'bit_set[E]' from 'untyped integer'")
	testing.expect_value(t, int_diagnostics.messages[0].primary.start, u64(10))
	testing.expect_value(t, int_diagnostics.messages[0].primary.end, u64(11))
	// Untyped floats convert the same way, naming their own kind.
	ratio_text, ratio_error := artifact_constant_rational(artifact, 0, "3/2")
	if !testing.expect_value(t, ratio_error, Error.None) || ratio_text == 0 {
		return
	}
	ratio := Operand{constant = ratio_text}
	float_diagnostics: operator_case
	_, float_found, float_error := binary(artifact, .Eq, {type = flag_set}, ratio, boolean, whole, set_span, lit_span, "b", "1.5", &float_diagnostics)
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].message, "Cannot convert untyped value '1.5' to 'bit_set[E]' from 'untyped float'")
	// Differently built sets mismatch with structural names at
	// the whole span.
	mismatch_diagnostics: operator_case
	_, mismatch_found, mismatch_error := binary(artifact, .Eq, {type = flag_set}, {type = other_set}, boolean, whole, set_span, lit_span, "b", "c", &mismatch_diagnostics)
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_found, 1)
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'bit_set[E]' and 'bit_set[F]'.")
	testing.expect_value(t, mismatch_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, mismatch_diagnostics.messages[0].primary.end, u64(11))
	// Typed outsiders mismatch the same way.
	typed_diagnostics: operator_case
	_, typed_found, typed_error := binary(artifact, .Eq, {type = flag_set}, {type = i32}, boolean, whole, set_span, lit_span, "b", "v", &typed_diagnostics)
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'bit_set[E]' and 'i32'.")
	// Same-typed sets compare cleanly for equality and order.
	clean_diagnostics: operator_case
	clean_result, clean_found, clean_error := binary(artifact, .Eq, {type = flag_set}, {type = flag_set}, boolean, whole, set_span, lit_span, "b", "d", &clean_diagnostics)
	testing.expect_value(t, clean_error, Error.None)
	testing.expect_value(t, clean_found, 0)
	testing.expect_value(t, clean_result.type, boolean)
	ordered_diagnostics: operator_case
	ordered_result, ordered_found, ordered_error := binary(artifact, .Lt, {type = flag_set}, {type = flag_set}, boolean, whole, set_span, lit_span, "b", "d", &ordered_diagnostics)
	testing.expect_value(t, ordered_error, Error.None)
	testing.expect_value(t, ordered_found, 0)
	// Explicit backings render structurally and compare by
	// underlying: same-backing pairs stay clean while mixed
	// backings mismatch with both sides spelled out.
	u16 := operator_int(t, artifact, false, 16)
	if u16 == 0 {
		return
	}
	backed, backed_error := artifact_bit_set(artifact, enumeration, u16, 0, 0, false, operator_description(), scratch)
	if !testing.expect_value(t, backed_error, Error.None) || backed == 0 {
		return
	}
	backed_diagnostics: operator_case
	_, backed_found, backed_convert_error := binary(artifact, .Eq, {type = backed}, one, boolean, whole, set_span, lit_span, "b", "1", &backed_diagnostics)
	testing.expect_value(t, backed_convert_error, Error.None)
	testing.expect_value(t, backed_found, 1)
	testing.expect_value(t, backed_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'bit_set[E; u16]' from 'untyped integer'")
	other_backed, other_backed_error := artifact_bit_set(artifact, other_enum, u16, 0, 0, false, operator_description(), scratch)
	if !testing.expect_value(t, other_backed_error, Error.None) || other_backed == 0 {
		return
	}
	mixed_diagnostics: operator_case
	_, mixed_found, mixed_error := binary(artifact, .Eq, {type = flag_set}, {type = other_backed}, boolean, whole, set_span, lit_span, "b", "c", &mixed_diagnostics)
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'bit_set[E]' and 'bit_set[F; u16]'.")
	testing.expect_value(t, ordered_result.type, boolean)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_nil_binary :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	link, link_error := artifact_pointer(artifact, int_type)
	enumeration := operator_enum(t, artifact, "0", "1")
	if int_type == 0 || boolean == 0 || root == 0 || enumeration == 0 {
		return
	}
	if !testing.expect_value(t, link_error, Error.None) || link == 0 {
		return
	}
	op_span := source.Span{1, 8, 9}
	live_span := source.Span{1, 5, 6}
	nil_span := source.Span{1, 10, 13}
	binary :: proc(artifact: Artifact, op: Binary_Op, live: Operand, live_spelling, nil_spelling: string, op_span, live_span, nil_span: source.Span, nil_first, both_nil: bool, diagnostics: ^operator_case) -> (int, Error) {
		return check_nil_binary(artifact, op, live, live_spelling, nil_spelling, op_span, live_span, nil_span, nil_first, both_nil, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	// A typed live side converts `nil` toward its goal at the
	// nil span.
	int_diagnostics: operator_case
	int_found, int_error := binary(artifact, .Add, {type = int_type}, "i", "nil", op_span, live_span, nil_span, false, false, &int_diagnostics)
	testing.expect_value(t, int_error, Error.None)
	testing.expect_value(t, int_found, 1)
	testing.expect_value(t, int_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, int_diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, int_diagnostics.messages[0].primary.start, u64(10))
	testing.expect_value(t, int_diagnostics.messages[0].primary.end, u64(13))
	// A nilable live side mismatches in the binary style at a
	// point at the operator.
	pointer_diagnostics: operator_case
	pointer_found, pointer_error := binary(artifact, .Add, {type = link}, "p", "nil", op_span, live_span, nil_span, false, false, &pointer_diagnostics)
	testing.expect_value(t, pointer_error, Error.None)
	testing.expect_value(t, pointer_found, 1)
	testing.expect_value(t, pointer_diagnostics.messages[0].message, "Mismatched types in binary expression 'p + nil' : '^int' vs 'untyped nil'")
	testing.expect_value(t, pointer_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, pointer_diagnostics.messages[0].primary.end, u64(8))
	// Both `nil` keeps the numeric-only shape at the point.
	both_diagnostics: operator_case
	both_found, both_error := binary(artifact, .Add, {}, "nil", "nil", op_span, live_span, nil_span, false, true, &both_diagnostics)
	testing.expect_value(t, both_error, Error.None)
	testing.expect_value(t, both_found, 1)
	testing.expect_value(t, both_diagnostics.messages[0].message, "Operator '+' is only allowed with numeric expressions")
	testing.expect_value(t, both_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, both_diagnostics.messages[0].primary.end, u64(8))
	// An untyped live side converts toward the right side at
	// the left span, in either order.
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	left_diagnostics: operator_case
	left_found, left_error := binary(artifact, .Add, one, "1", "nil", op_span, live_span, nil_span, false, false, &left_diagnostics)
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot convert untyped value '1' to 'untyped nil' from 'untyped integer'")
	testing.expect_value(t, left_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, left_diagnostics.messages[0].primary.end, u64(6))
	right_diagnostics: operator_case
	right_found, right_error := binary(artifact, .Add, one, "1", "nil", op_span, live_span, nil_span, true, false, &right_diagnostics)
	testing.expect_value(t, right_error, Error.None)
	testing.expect_value(t, right_found, 1)
	testing.expect_value(t, right_diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'untyped integer' from 'untyped nil'")
	testing.expect_value(t, right_diagnostics.messages[0].primary.start, u64(10))
	testing.expect_value(t, right_diagnostics.messages[0].primary.end, u64(13))
	// A nil shift count converts toward the count goal.
	shift_diagnostics: operator_case
	shift_found, shift_error := binary(artifact, .Shl, {type = int_type}, "i", "nil", op_span, live_span, nil_span, false, false, &shift_diagnostics)
	testing.expect_value(t, shift_error, Error.None)
	testing.expect_value(t, shift_found, 1)
	testing.expect_value(t, shift_diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'untyped integer' from 'untyped nil'")
	// A nil shift base checks only the count: a signed count
	// reports the amount shape at the count span.
	base_diagnostics: operator_case
	base_found, base_error := binary(artifact, .Shl, {type = int_type}, "i", "nil", op_span, live_span, nil_span, true, false, &base_diagnostics)
	testing.expect_value(t, base_error, Error.None)
	testing.expect_value(t, base_found, 1)
	testing.expect_value(t, base_diagnostics.messages[0].message, "Shift amount 'i' must be an unsigned integer")
	testing.expect_value(t, base_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, base_diagnostics.messages[0].primary.end, u64(6))
	// A valid count under a nil base reports nothing.
	calm_diagnostics: operator_case
	calm_found, calm_error := binary(artifact, .Shl, one, "1", "nil", op_span, live_span, nil_span, true, false, &calm_diagnostics)
	testing.expect_value(t, calm_error, Error.None)
	testing.expect_value(t, calm_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_nil_unary :: proc(t: ^testing.T) {
	op_span := source.Span{1, 8, 9}
	unary :: proc(op: Unary_Op, spelling: string, op_span: source.Span, diagnostics: ^operator_case) -> (int, Error) {
		return check_nil_unary(op, spelling, op_span, context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	// Sign over `nil` names the spelling in the not-allowed
	// shape at a point at the operator.
	neg_diagnostics: operator_case
	neg_found, neg_error := unary(.Neg, "nil", op_span, &neg_diagnostics)
	testing.expect_value(t, neg_error, Error.None)
	testing.expect_value(t, neg_found, 1)
	testing.expect_value(t, neg_diagnostics.messages[0].code, "SEM010")
	testing.expect_value(t, neg_diagnostics.messages[0].message, "Operator '-' is not allowed with 'nil'")
	testing.expect_value(t, neg_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, neg_diagnostics.messages[0].primary.end, u64(8))
	pos_diagnostics: operator_case
	pos_found, pos_error := unary(.Pos, "nil", op_span, &pos_diagnostics)
	testing.expect_value(t, pos_error, Error.None)
	testing.expect_value(t, pos_found, 1)
	testing.expect_value(t, pos_diagnostics.messages[0].message, "Operator '+' is not allowed with 'nil'")
	// Logical not keeps the boolean-only shape.
	not_diagnostics: operator_case
	not_found, not_error := unary(.Not, "nil", op_span, &not_diagnostics)
	testing.expect_value(t, not_error, Error.None)
	testing.expect_value(t, not_found, 1)
	testing.expect_value(t, not_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, not_diagnostics.messages[0].message, "Operator '!' is only allowed on boolean expressions")
	// Complement keeps the integers-booleans-bitsets shape.
	flip_diagnostics: operator_case
	flip_found, flip_error := unary(.Complement, "nil", op_span, &flip_diagnostics)
	testing.expect_value(t, flip_error, Error.None)
	testing.expect_value(t, flip_found, 1)
	testing.expect_value(t, flip_diagnostics.messages[0].message, "Operator '~' is only allowed with integers, booleans, or bit sets")
}

@(test)
operators_compare_nil_matrix :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	text := operator_string(t, artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	link, link_error := artifact_pointer(artifact, i32)
	items, items_error := artifact_slice(artifact, i32)
	table, table_error := artifact_map(artifact, text, i32)
	enumeration := operator_enum(t, artifact, "0", "1")
	flag_set, flag_set_error := artifact_bit_set(artifact, enumeration, 0, 0, 0, false, operator_description(), scratch)
	tagged, tagged_error := artifact_union(artifact, fields)
	routine, routine_error := artifact_proc(artifact, params, results, "odin")
	if int_type == 0 || i32 == 0 || boolean == 0 || text == 0 || root == 0 || fields == 0 || params == 0 || results == 0 {
		return
	}
	if !testing.expect_value(t, link_error, Error.None) || link == 0 {
		return
	}
	if !testing.expect_value(t, items_error, Error.None) || items == 0 {
		return
	}
	if !testing.expect_value(t, table_error, Error.None) || table == 0 {
		return
	}
	if enumeration == 0 {
		return
	}
	if !testing.expect_value(t, flag_set_error, Error.None) || flag_set == 0 {
		return
	}
	if !testing.expect_value(t, tagged_error, Error.None) || tagged == 0 {
		return
	}
	if !testing.expect_value(t, routine_error, Error.None) || routine == 0 {
		return
	}
	whole := source.Span{1, 5, 10}
	live_span := source.Span{1, 5, 6}
	nil_span := source.Span{1, 9, 10}
	// Both `nil` never compares, at the whole span.
	both_diagnostics: operator_case
	_, both_found, both_error := check_nil_comparison(artifact, .Eq, {}, "nil", "nil", boolean, whole, whole, nil_span, nil_span, true, true, operator_description(), scratch, both_diagnostics.messages[:], both_diagnostics.labels[:], both_diagnostics.text[:])
	testing.expect_value(t, both_error, Error.None)
	testing.expect_value(t, both_found, 1)
	testing.expect_value(t, both_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, both_diagnostics.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '==' is not defined for it.")
	testing.expect_value(t, both_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, both_diagnostics.messages[0].primary.end, u64(10))
	// Nilable goals compare for equality with no folding, in
	// either operand order.
	nilables := [?]Type_ID{link, items, table, enumeration, flag_set, tagged, routine}
	for goal in nilables {
		live := Operand{type = goal}
		right_diagnostics: operator_case
		right_result, right_found, right_error := check_nil_comparison(artifact, .Eq, live, "v", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, right_diagnostics.messages[:], right_diagnostics.labels[:], right_diagnostics.text[:])
		testing.expect_value(t, right_error, Error.None)
		testing.expect_value(t, right_found, 0)
		testing.expect_value(t, right_result.type, boolean)
		left_diagnostics: operator_case
		left_result, left_found, left_error := check_nil_comparison(artifact, .Ne, live, "v", "nil", boolean, whole, whole, live_span, nil_span, true, false, operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
		testing.expect_value(t, left_error, Error.None)
		testing.expect_value(t, left_found, 0)
		testing.expect_value(t, left_result.type, boolean)
	}
	// A non-nilable goal converts the nil spelling toward the
	// goal at the nil span.
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	typed_int := Operand{type = int_type}
	int_diagnostics: operator_case
	_, int_found, int_error := check_nil_comparison(artifact, .Eq, typed_int, "i", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, int_diagnostics.messages[:], int_diagnostics.labels[:], int_diagnostics.text[:])
	testing.expect_value(t, int_error, Error.None)
	testing.expect_value(t, int_found, 1)
	testing.expect_value(t, int_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, int_diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, int_diagnostics.messages[0].primary.start, u64(9))
	testing.expect_value(t, int_diagnostics.messages[0].primary.end, u64(10))
	untyped_diagnostics: operator_case
	_, untyped_found, untyped_error := check_nil_comparison(artifact, .Eq, one, "1", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, untyped_diagnostics.messages[:], untyped_diagnostics.labels[:], untyped_diagnostics.text[:])
	testing.expect_value(t, untyped_error, Error.None)
	testing.expect_value(t, untyped_found, 1)
	testing.expect_value(t, untyped_diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'untyped integer' from 'untyped nil'")
	// Ordered operators never order against `nil`: nilable
	// goals name `nil` at the whole span.
	ordered_nilables := [?]Type_ID{link, enumeration, flag_set, tagged, routine}
	for goal in ordered_nilables {
		live := Operand{type = goal}
		right_diagnostics: operator_case
		_, right_found, right_error := check_nil_comparison(artifact, .Lt, live, "v", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, right_diagnostics.messages[:], right_diagnostics.labels[:], right_diagnostics.text[:])
		testing.expect_value(t, right_error, Error.None)
		testing.expect_value(t, right_found, 1)
		testing.expect_value(t, right_diagnostics.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
		testing.expect_value(t, right_diagnostics.messages[0].primary.start, u64(5))
		testing.expect_value(t, right_diagnostics.messages[0].primary.end, u64(10))
		left_diagnostics: operator_case
		_, left_found, left_error := check_nil_comparison(artifact, .Ge, live, "v", "nil", boolean, whole, whole, nil_span, live_span, true, false, operator_description(), scratch, left_diagnostics.messages[:], left_diagnostics.labels[:], left_diagnostics.text[:])
		testing.expect_value(t, left_error, Error.None)
		testing.expect_value(t, left_found, 1)
		testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '>=' is not defined for it.")
	}
	// Slices and maps on the right of an ordered operator name
	// the goal itself; on the left they still name `nil`.
	slice_live := Operand{type = items}
	slice_diagnostics: operator_case
	_, slice_found, slice_error := check_nil_comparison(artifact, .Lt, slice_live, "s", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, slice_diagnostics.messages[:], slice_diagnostics.labels[:], slice_diagnostics.text[:])
	testing.expect_value(t, slice_error, Error.None)
	testing.expect_value(t, slice_found, 1)
	testing.expect_value(t, slice_diagnostics.messages[0].message, "Cannot compare expression. Type '[]i32' is not simply comparable, so operator '<' is not defined for it.")
	map_live := Operand{type = table}
	map_diagnostics: operator_case
	_, map_found, map_error := check_nil_comparison(artifact, .Ge, map_live, "m", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, map_diagnostics.messages[:], map_diagnostics.labels[:], map_diagnostics.text[:])
	testing.expect_value(t, map_error, Error.None)
	testing.expect_value(t, map_found, 1)
	testing.expect_value(t, map_diagnostics.messages[0].message, "Cannot compare expression. Type 'map[string]i32' is not simply comparable, so operator '>=' is not defined for it.")
	flipped_diagnostics: operator_case
	_, flipped_found, flipped_error := check_nil_comparison(artifact, .Lt, slice_live, "s", "nil", boolean, whole, whole, nil_span, live_span, true, false, operator_description(), scratch, flipped_diagnostics.messages[:], flipped_diagnostics.labels[:], flipped_diagnostics.text[:])
	testing.expect_value(t, flipped_error, Error.None)
	testing.expect_value(t, flipped_found, 1)
	testing.expect_value(t, flipped_diagnostics.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
	// Ordered comparison against a non-nilable goal converts at
	// the nil span.
	ordered_int_diagnostics: operator_case
	_, ordered_int_found, ordered_int_error := check_nil_comparison(artifact, .Lt, typed_int, "i", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, ordered_int_diagnostics.messages[:], ordered_int_diagnostics.labels[:], ordered_int_diagnostics.text[:])
	testing.expect_value(t, ordered_int_error, Error.None)
	testing.expect_value(t, ordered_int_found, 1)
	testing.expect_value(t, ordered_int_diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	// An invalid operator fails closed without diagnosing.
	invalid_diagnostics: operator_case
	_, invalid_found, invalid_error := check_nil_comparison(artifact, .Invalid, typed_int, "i", "nil", boolean, whole, whole, live_span, nil_span, false, false, operator_description(), scratch, invalid_diagnostics.messages[:], invalid_diagnostics.labels[:], invalid_diagnostics.text[:])
	testing.expect_value(t, invalid_error, Error.Invalid_Kind)
	testing.expect_value(t, invalid_found, 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}


@(test)
operators_compare_any :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	int_type := operator_int(t, artifact, true, 0)
	any_type, any_error := artifact_type(artifact, .Any)
	if boolean == 0 || int_type == 0 {
		return
	}
	if !testing.expect_value(t, any_error, Error.None) || any_type == 0 {
		return
	}
	whole := source.Span{1, 5, 12}
	op_span := source.Span{1, 8, 9}
	live_span := source.Span{1, 5, 6}
	lit_span := source.Span{1, 10, 12}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, span, whole, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, span, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	// Same-type equality names `any` incomparable at the whole span.
	same_diagnostics: operator_case
	_, same_found, same_error := binary(artifact, .Eq, {type = any_type}, {type = any_type}, boolean, op_span, whole, live_span, lit_span, "v", "w", &same_diagnostics)
	testing.expect_value(t, same_error, Error.None)
	testing.expect_value(t, same_found, 1)
	testing.expect_value(t, same_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, same_diagnostics.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '==' is not defined for it.")
	testing.expect_value(t, same_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, same_diagnostics.messages[0].primary.end, u64(12))
	// Order takes the same shape with its own operator.
	ordered_diagnostics: operator_case
	_, ordered_found, ordered_error := binary(artifact, .Lt, {type = any_type}, {type = any_type}, boolean, op_span, whole, live_span, lit_span, "v", "w", &ordered_diagnostics)
	testing.expect_value(t, ordered_error, Error.None)
	testing.expect_value(t, ordered_found, 1)
	testing.expect_value(t, ordered_diagnostics.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, ordered_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, ordered_diagnostics.messages[0].primary.end, u64(12))
	// Mixed pairs name the `any` side from either position.
	left_diagnostics: operator_case
	_, left_found, left_error := binary(artifact, .Eq, {type = any_type}, {type = int_type}, boolean, op_span, whole, live_span, lit_span, "v", "i", &left_diagnostics)
	testing.expect_value(t, left_error, Error.None)
	testing.expect_value(t, left_found, 1)
	testing.expect_value(t, left_diagnostics.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '==' is not defined for it.")
	right_diagnostics: operator_case
	_, right_found, right_error := binary(artifact, .Eq, {type = int_type}, {type = any_type}, boolean, op_span, whole, live_span, lit_span, "i", "v", &right_diagnostics)
	testing.expect_value(t, right_error, Error.None)
	testing.expect_value(t, right_found, 1)
	testing.expect_value(t, right_diagnostics.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '==' is not defined for it.")
	// Untyped integers convert toward `any` in the got-shape at the literal span.
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	int_diagnostics: operator_case
	_, int_found, int_error := binary(artifact, .Eq, {type = any_type}, one, boolean, op_span, whole, live_span, lit_span, "v", "1", &int_diagnostics)
	testing.expect_value(t, int_error, Error.None)
	testing.expect_value(t, int_found, 1)
	testing.expect_value(t, int_diagnostics.messages[0].message, "Cannot convert '1' to 'any' from 'untyped integer', got 1")
	testing.expect_value(t, int_diagnostics.messages[0].primary.start, u64(10))
	testing.expect_value(t, int_diagnostics.messages[0].primary.end, u64(12))
	// Fractional rationals fold through the truncation renderer.
	ratio_text, ratio_error := artifact_constant_rational(artifact, 0, "3/2")
	if !testing.expect_value(t, ratio_error, Error.None) || ratio_text == 0 {
		return
	}
	ratio := Operand{constant = ratio_text}
	float_diagnostics: operator_case
	_, float_found, float_error := binary(artifact, .Eq, {type = any_type}, ratio, boolean, op_span, whole, live_span, lit_span, "v", "1.5", &float_diagnostics)
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].message, "Cannot convert '1.5' to 'any' from 'untyped float', got 3.0/2")
	// Booleans and strings convert the same way, quoting source.
	truthy := Operand{constant = operator_bool_const(t, artifact, 0, true)}
	bool_diagnostics: operator_case
	_, bool_found, bool_error := binary(artifact, .Eq, {type = any_type}, truthy, boolean, op_span, whole, live_span, lit_span, "v", "true", &bool_diagnostics)
	testing.expect_value(t, bool_error, Error.None)
	testing.expect_value(t, bool_found, 1)
	testing.expect_value(t, bool_diagnostics.messages[0].message, "Cannot convert 'true' to 'any' from 'untyped bool', got true")
	word := Operand{constant = operator_string_const(t, artifact, 0, "s")}
	string_diagnostics: operator_case
	_, string_found, string_error := binary(artifact, .Eq, {type = any_type}, word, boolean, op_span, whole, live_span, lit_span, "v", "\"s\"", &string_diagnostics)
	testing.expect_value(t, string_error, Error.None)
	testing.expect_value(t, string_found, 1)
	testing.expect_value(t, string_diagnostics.messages[0].message, "Cannot convert '\"s\"' to 'any' from 'untyped string', got \"s\"")
	// Arithmetic against typed sides keeps the binary mismatch at the operator point.
	arith_diagnostics: operator_case
	_, arith_found, arith_error := binary(artifact, .Add, {type = any_type}, {type = int_type}, boolean, op_span, whole, live_span, lit_span, "v", "i", &arith_diagnostics)
	testing.expect_value(t, arith_error, Error.None)
	testing.expect_value(t, arith_found, 1)
	testing.expect_value(t, arith_diagnostics.messages[0].message, "Mismatched types in binary expression 'v + i' : 'any' vs 'int'")
	testing.expect_value(t, arith_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, arith_diagnostics.messages[0].primary.end, u64(8))
	// Equality against `nil` concludes cleanly.
	nil_diagnostics: operator_case
	nil_result, nil_found, nil_error := check_nil_comparison(artifact, .Eq, {type = any_type}, "v", "nil", boolean, whole, whole, live_span, lit_span, false, false, operator_description(), scratch, nil_diagnostics.messages[:], nil_diagnostics.labels[:], nil_diagnostics.text[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, nil_found, 0)
	testing.expect_value(t, nil_result.type, boolean)
	// Right-`nil` order names `any` incomparable at the whole span.
	nil_ordered_diagnostics: operator_case
	_, nil_ordered_found, nil_ordered_error := check_nil_comparison(artifact, .Lt, {type = any_type}, "v", "nil", boolean, whole, whole, live_span, lit_span, false, false, operator_description(), scratch, nil_ordered_diagnostics.messages[:], nil_ordered_diagnostics.labels[:], nil_ordered_diagnostics.text[:])
	testing.expect_value(t, nil_ordered_error, Error.None)
	testing.expect_value(t, nil_ordered_found, 1)
	testing.expect_value(t, nil_ordered_diagnostics.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, nil_ordered_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, nil_ordered_diagnostics.messages[0].primary.end, u64(12))
	// Left-`nil` order keeps the nilable shape naming `nil`.
	nil_left_diagnostics: operator_case
	_, nil_left_found, nil_left_error := check_nil_comparison(artifact, .Lt, {type = any_type}, "v", "nil", boolean, whole, whole, live_span, lit_span, true, false, operator_description(), scratch, nil_left_diagnostics.messages[:], nil_left_diagnostics.labels[:], nil_left_diagnostics.text[:])
	testing.expect_value(t, nil_left_error, Error.None)
	testing.expect_value(t, nil_left_found, 1)
	testing.expect_value(t, nil_left_diagnostics.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_compare_cstring_typeid :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	cstring_type, cstring_error := artifact_type(artifact, .CString)
	typeid_type, typeid_error := artifact_type(artifact, .Typeid)
	if boolean == 0 {
		return
	}
	if !testing.expect_value(t, cstring_error, Error.None) || cstring_type == 0 {
		return
	}
	if !testing.expect_value(t, typeid_error, Error.None) || typeid_type == 0 {
		return
	}
	whole := source.Span{1, 5, 15}
	op_span := source.Span{1, 8, 9}
	live_span := source.Span{1, 5, 6}
	lit_span := source.Span{1, 10, 15}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, span, whole, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, span, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	lit := Operand{constant = operator_string_const(t, artifact, 0, "lit")}
	// `cstring` against a literal concludes cleanly for equality and order alike.
	eq_diagnostics: operator_case
	eq_result, eq_found, eq_error := binary(artifact, .Eq, {type = cstring_type}, lit, boolean, op_span, whole, live_span, lit_span, "s", "\"lit\"", &eq_diagnostics)
	testing.expect_value(t, eq_error, Error.None)
	testing.expect_value(t, eq_found, 0)
	testing.expect_value(t, eq_result.type, boolean)
	ne_diagnostics: operator_case
	_, ne_found, ne_error := binary(artifact, .Ne, {type = cstring_type}, lit, boolean, op_span, whole, live_span, lit_span, "s", "\"lit\"", &ne_diagnostics)
	testing.expect_value(t, ne_error, Error.None)
	testing.expect_value(t, ne_found, 0)
	ordered_diagnostics: operator_case
	_, ordered_found, ordered_error := binary(artifact, .Lt, {type = cstring_type}, lit, boolean, op_span, whole, live_span, lit_span, "s", "\"lit\"", &ordered_diagnostics)
	testing.expect_value(t, ordered_error, Error.None)
	testing.expect_value(t, ordered_found, 0)
	// Same-typed `cstring` pairs conclude cleanly the same way.
	pair_diagnostics: operator_case
	_, pair_found, pair_error := binary(artifact, .Eq, {type = cstring_type}, {type = cstring_type}, boolean, op_span, whole, live_span, lit_span, "s", "r", &pair_diagnostics)
	testing.expect_value(t, pair_error, Error.None)
	testing.expect_value(t, pair_found, 0)
	pair_ordered_diagnostics: operator_case
	_, pair_ordered_found, pair_ordered_error := binary(artifact, .Lt, {type = cstring_type}, {type = cstring_type}, boolean, op_span, whole, live_span, lit_span, "s", "r", &pair_ordered_diagnostics)
	testing.expect_value(t, pair_ordered_error, Error.None)
	testing.expect_value(t, pair_ordered_found, 0)
	// `cstring` addition takes the concatenation shape: a
	// non-constant leading side points at the operator, while a
	// constant leading side keeps the whole binary.
	concat_diagnostics: operator_case
	_, concat_found, concat_error := binary(artifact, .Add, {type = cstring_type}, lit, boolean, op_span, whole, live_span, lit_span, "s", "\"lit\"", &concat_diagnostics)
	testing.expect_value(t, concat_error, Error.None)
	testing.expect_value(t, concat_found, 1)
	testing.expect_value(t, concat_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, concat_diagnostics.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, concat_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, concat_diagnostics.messages[0].primary.end, u64(8))
	leading_diagnostics: operator_case
	_, leading_found, leading_error := binary(artifact, .Add, lit, {type = cstring_type}, boolean, op_span, whole, live_span, lit_span, "\"lit\"", "s", &leading_diagnostics)
	testing.expect_value(t, leading_error, Error.None)
	testing.expect_value(t, leading_found, 1)
	testing.expect_value(t, leading_diagnostics.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, leading_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, leading_diagnostics.messages[0].primary.end, u64(15))
	// Same-typed `typeid` equality concludes cleanly.
	typeid_diagnostics: operator_case
	typeid_eq_result, typeid_eq_found, typeid_eq_error := binary(artifact, .Eq, {type = typeid_type}, {type = typeid_type}, boolean, op_span, whole, live_span, lit_span, "t", "u", &typeid_diagnostics)
	testing.expect_value(t, typeid_eq_error, Error.None)
	testing.expect_value(t, typeid_eq_found, 0)
	testing.expect_value(t, typeid_eq_result.type, boolean)
	// `typeid` order takes the pairwise shape at the whole span.
	typeid_ordered_diagnostics: operator_case
	_, typeid_ordered_found, typeid_ordered_error := binary(artifact, .Lt, {type = typeid_type}, {type = typeid_type}, boolean, op_span, whole, live_span, lit_span, "t", "u", &typeid_ordered_diagnostics)
	testing.expect_value(t, typeid_ordered_error, Error.None)
	testing.expect_value(t, typeid_ordered_found, 1)
	testing.expect_value(t, typeid_ordered_diagnostics.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'typeid' and 'typeid'.")
	testing.expect_value(t, typeid_ordered_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, typeid_ordered_diagnostics.messages[0].primary.end, u64(15))
	// Equality against `nil` concludes cleanly for both kinds.
	cstring_nil_diagnostics: operator_case
	cstring_nil_result, cstring_nil_found, cstring_nil_error := check_nil_comparison(artifact, .Eq, {type = cstring_type}, "s", "nil", boolean, whole, whole, live_span, lit_span, false, false, operator_description(), scratch, cstring_nil_diagnostics.messages[:], cstring_nil_diagnostics.labels[:], cstring_nil_diagnostics.text[:])
	testing.expect_value(t, cstring_nil_error, Error.None)
	testing.expect_value(t, cstring_nil_found, 0)
	testing.expect_value(t, cstring_nil_result.type, boolean)
	typeid_nil_diagnostics: operator_case
	typeid_nil_result, typeid_nil_found, typeid_nil_error := check_nil_comparison(artifact, .Eq, {type = typeid_type}, "t", "nil", boolean, whole, whole, live_span, lit_span, false, false, operator_description(), scratch, typeid_nil_diagnostics.messages[:], typeid_nil_diagnostics.labels[:], typeid_nil_diagnostics.text[:])
	testing.expect_value(t, typeid_nil_error, Error.None)
	testing.expect_value(t, typeid_nil_found, 0)
	testing.expect_value(t, typeid_nil_result.type, boolean)
	// Right-`nil` order concludes cleanly for `cstring` but keeps
	// the pairwise shape for `typeid` from either side.
	cstring_ordered_diagnostics: operator_case
	_, cstring_ordered_found, cstring_ordered_error := check_nil_comparison(artifact, .Lt, {type = cstring_type}, "s", "nil", boolean, whole, whole, live_span, lit_span, false, false, operator_description(), scratch, cstring_ordered_diagnostics.messages[:], cstring_ordered_diagnostics.labels[:], cstring_ordered_diagnostics.text[:])
	testing.expect_value(t, cstring_ordered_error, Error.None)
	testing.expect_value(t, cstring_ordered_found, 0)
	typeid_right_diagnostics: operator_case
	_, typeid_right_found, typeid_right_error := check_nil_comparison(artifact, .Lt, {type = typeid_type}, "t", "nil", boolean, whole, whole, live_span, lit_span, false, false, operator_description(), scratch, typeid_right_diagnostics.messages[:], typeid_right_diagnostics.labels[:], typeid_right_diagnostics.text[:])
	testing.expect_value(t, typeid_right_error, Error.None)
	testing.expect_value(t, typeid_right_found, 1)
	testing.expect_value(t, typeid_right_diagnostics.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'typeid' and 'typeid'.")
	typeid_left_diagnostics: operator_case
	_, typeid_left_found, typeid_left_error := check_nil_comparison(artifact, .Lt, {type = typeid_type}, "t", "nil", boolean, whole, whole, live_span, lit_span, true, false, operator_description(), scratch, typeid_left_diagnostics.messages[:], typeid_left_diagnostics.labels[:], typeid_left_diagnostics.text[:])
	testing.expect_value(t, typeid_left_error, Error.None)
	testing.expect_value(t, typeid_left_found, 1)
	testing.expect_value(t, typeid_left_diagnostics.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'typeid' and 'typeid'.")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
@(test)
operators_bit_set_arithmetic :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	enumeration := operator_enum(t, artifact, "0", "1")
	flag_set, flag_set_error := artifact_bit_set(artifact, enumeration, 0, 0, 0, false, operator_description(), scratch)
	if boolean == 0 || root == 0 || enumeration == 0 {
		return
	}
	if !testing.expect_value(t, flag_set_error, Error.None) || flag_set == 0 {
		return
	}
	whole := source.Span{1, 5, 11}
	op_span := source.Span{1, 8, 9}
	live_span := source.Span{1, 5, 6}
	lit_span := source.Span{1, 10, 11}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, span, whole, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, span, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	// Same-typed pairs under `+` and `-` conclude cleanly answering the set.
	add_diagnostics: operator_case
	add_result, add_found, add_error := binary(artifact, .Add, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &add_diagnostics)
	testing.expect_value(t, add_error, Error.None)
	testing.expect_value(t, add_found, 0)
	testing.expect_value(t, add_result.type, flag_set)
	sub_diagnostics: operator_case
	sub_result, sub_found, sub_error := binary(artifact, .Sub, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &sub_diagnostics)
	testing.expect_value(t, sub_error, Error.None)
	testing.expect_value(t, sub_found, 0)
	testing.expect_value(t, sub_result.type, flag_set)
	// `*` and `/` take the dedicated bit-set shape at the operator point.
	mul_diagnostics: operator_case
	_, mul_found, mul_error := binary(artifact, .Mul, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &mul_diagnostics)
	testing.expect_value(t, mul_error, Error.None)
	testing.expect_value(t, mul_found, 1)
	testing.expect_value(t, mul_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, mul_diagnostics.messages[0].message, "Operator '*' is not allowed with bit sets")
	testing.expect_value(t, mul_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, mul_diagnostics.messages[0].primary.end, u64(8))
	quo_diagnostics: operator_case
	_, quo_found, quo_error := binary(artifact, .Quo, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &quo_diagnostics)
	testing.expect_value(t, quo_error, Error.None)
	testing.expect_value(t, quo_found, 1)
	testing.expect_value(t, quo_diagnostics.messages[0].message, "Operator '/' is not allowed with bit sets")
	testing.expect_value(t, quo_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, quo_diagnostics.messages[0].primary.end, u64(8))
	// Every bitwise operator concludes cleanly for same-typed pairs.
	or_diagnostics: operator_case
	or_result, or_found, or_error := binary(artifact, .Bit_Or, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &or_diagnostics)
	testing.expect_value(t, or_error, Error.None)
	testing.expect_value(t, or_found, 0)
	testing.expect_value(t, or_result.type, flag_set)
	and_diagnostics: operator_case
	_, and_found, and_error := binary(artifact, .Bit_And, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &and_diagnostics)
	testing.expect_value(t, and_error, Error.None)
	testing.expect_value(t, and_found, 0)
	xor_diagnostics: operator_case
	_, xor_found, xor_error := binary(artifact, .Bit_Xor, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &xor_diagnostics)
	testing.expect_value(t, xor_error, Error.None)
	testing.expect_value(t, xor_found, 0)
	mask_diagnostics: operator_case
	_, mask_found, mask_error := binary(artifact, .And_Not, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &mask_diagnostics)
	testing.expect_value(t, mask_error, Error.None)
	testing.expect_value(t, mask_found, 0)
	// Shifts validate the count first: a bit-set count reports at
	// the count span, while a clean count rejects the base.
	shift_diagnostics: operator_case
	_, shift_found, shift_error := binary(artifact, .Shl, {type = flag_set}, {type = flag_set}, boolean, op_span, whole, live_span, lit_span, "b", "c", &shift_diagnostics)
	testing.expect_value(t, shift_error, Error.None)
	testing.expect_value(t, shift_found, 1)
	testing.expect_value(t, shift_diagnostics.messages[0].message, "Shift amount 'c' must be an unsigned integer")
	testing.expect_value(t, shift_diagnostics.messages[0].primary.start, u64(10))
	testing.expect_value(t, shift_diagnostics.messages[0].primary.end, u64(11))
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	base_diagnostics: operator_case
	_, base_found, base_error := binary(artifact, .Shl, {type = flag_set}, one, boolean, op_span, whole, live_span, lit_span, "b", "1", &base_diagnostics)
	testing.expect_value(t, base_error, Error.None)
	testing.expect_value(t, base_found, 1)
	testing.expect_value(t, base_diagnostics.messages[0].message, "Shifted operand 'b' must be an integer")
	testing.expect_value(t, base_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, base_diagnostics.messages[0].primary.end, u64(6))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
@(test)
operators_unary_bit_set_signs :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	enumeration := operator_enum(t, artifact, "0", "1")
	flag_set, flag_set_error := artifact_bit_set(artifact, enumeration, 0, 0, 0, false, operator_description(), scratch)
	if root == 0 || enumeration == 0 {
		return
	}
	if !testing.expect_value(t, flag_set_error, Error.None) || flag_set == 0 {
		return
	}
	// Signs over sets take the spelling shape at the operator point.
	neg_diagnostics: operator_case
	_, neg_found, neg_error := check_unary(artifact, .Neg, {type = flag_set}, {1, 8, 10}, "s", operator_description(), scratch, neg_diagnostics.messages[:], neg_diagnostics.labels[:], neg_diagnostics.text[:])
	testing.expect_value(t, neg_error, Error.None)
	testing.expect_value(t, neg_found, 1)
	testing.expect_value(t, neg_diagnostics.messages[0].code, "SEM010")
	testing.expect_value(t, neg_diagnostics.messages[0].message, "Operator '-' is not allowed with 's'")
	testing.expect_value(t, neg_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, neg_diagnostics.messages[0].primary.end, u64(8))
	pos_diagnostics: operator_case
	_, pos_found, pos_error := check_unary(artifact, .Pos, {type = flag_set}, {1, 8, 10}, "s", operator_description(), scratch, pos_diagnostics.messages[:], pos_diagnostics.labels[:], pos_diagnostics.text[:])
	testing.expect_value(t, pos_error, Error.None)
	testing.expect_value(t, pos_found, 1)
	testing.expect_value(t, pos_diagnostics.messages[0].message, "Operator '+' is not allowed with 's'")
	testing.expect_value(t, pos_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, pos_diagnostics.messages[0].primary.end, u64(8))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
@(test)
operators_bit_set_mixed :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	first := operator_enum(t, artifact, "0", "1")
	second := operator_enum(t, artifact, "0", "1")
	a, a_error := artifact_bit_set(artifact, first, 0, 0, 0, false, operator_description(), scratch)
	b, b_error := artifact_bit_set(artifact, second, 0, 0, 0, false, operator_description(), scratch)
	if boolean == 0 || root == 0 || first == 0 || second == 0 {
		return
	}
	if !testing.expect_value(t, a_error, Error.None) || a == 0 {
		return
	}
	if !testing.expect_value(t, b_error, Error.None) || b == 0 {
		return
	}
	whole := source.Span{1, 5, 11}
	op_span := source.Span{1, 8, 9}
	live_span := source.Span{1, 5, 6}
	lit_span := source.Span{1, 10, 11}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, span, whole, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, span, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	// Mixed sets mismatch in the caller's style: the anonymous test
	// enums have no nominal spelling, so both domains fall back to
	// the operand-type name while the shape and span stay exact.
	add_diagnostics: operator_case
	_, add_found, add_error := binary(artifact, .Add, {type = a}, {type = b}, boolean, op_span, whole, live_span, lit_span, "a", "b", &add_diagnostics)
	testing.expect_value(t, add_error, Error.None)
	testing.expect_value(t, add_found, 1)
	testing.expect_value(t, add_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, add_diagnostics.messages[0].message, "Mismatched types in binary expression 'a + b' : 'the operand type' vs 'the operand type'")
	testing.expect_value(t, add_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, add_diagnostics.messages[0].primary.end, u64(8))
	mul_diagnostics: operator_case
	_, mul_found, mul_error := binary(artifact, .Mul, {type = a}, {type = b}, boolean, op_span, whole, live_span, lit_span, "a", "b", &mul_diagnostics)
	testing.expect_value(t, mul_error, Error.None)
	testing.expect_value(t, mul_found, 1)
	testing.expect_value(t, mul_diagnostics.messages[0].message, "Mismatched types in binary expression 'a * b' : 'the operand type' vs 'the operand type'")
	testing.expect_value(t, mul_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, mul_diagnostics.messages[0].primary.end, u64(8))
	eq_diagnostics: operator_case
	_, eq_found, eq_error := binary(artifact, .Eq, {type = a}, {type = b}, boolean, op_span, whole, live_span, lit_span, "a", "b", &eq_diagnostics)
	testing.expect_value(t, eq_error, Error.None)
	testing.expect_value(t, eq_found, 1)
	testing.expect_value(t, eq_diagnostics.messages[0].message, "Cannot compare expression. Mismatched types 'the operand type' and 'the operand type'.")
	testing.expect_value(t, eq_diagnostics.messages[0].primary.start, u64(5))
	testing.expect_value(t, eq_diagnostics.messages[0].primary.end, u64(11))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
proc_convention_queries_normalize :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	int_type := operator_int(t, artifact, true, 0)
	if int_type == 0 {
		return
	}
	plain := declare_proc_type(t, artifact, "", []Type_ID{}, []Type_ID{})
	cconv := declare_proc_type(t, artifact, "\"c\"", []Type_ID{}, []Type_ID{})
	ctxless := declare_proc_type(t, artifact, "\"contextless\"", []Type_ID{int_type}, []Type_ID{})
	if plain == 0 || cconv == 0 || ctxless == 0 {
		return
	}
	testing.expect(t, !proc_is_contextless(artifact, plain))
	testing.expect(t, !proc_is_contextless(artifact, cconv))
	testing.expect(t, proc_is_contextless(artifact, ctxless))
	testing.expect(t, !proc_is_contextless(artifact, int_type))
	if head, head_ok := proc_calling_head(artifact, plain, scratch); head_ok {
		testing.expect_value(t, head, "proc")
	} else {
		testing.expect(t, false)
	}
	if head, head_ok := proc_calling_head(artifact, cconv, scratch); head_ok {
		testing.expect_value(t, head, "proc \"cdecl\" ")
	} else {
		testing.expect(t, false)
	}
	if head, head_ok := proc_calling_head(artifact, ctxless, scratch); head_ok {
		testing.expect_value(t, head, "proc \"contextless\" ")
	} else {
		testing.expect(t, false)
	}
	_, non_ok := proc_calling_head(artifact, int_type, scratch)
	testing.expect(t, !non_ok)
}

@(test)
operators_accept_matrix_shapes :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	f32, _ := artifact_float(artifact, 32)
	i32, _ := artifact_integer(artifact, true, 32)
	square, _ := artifact_matrix(artifact, f32, 2, 2)
	wide, _ := artifact_matrix(artifact, f32, 2, 3)
	tall, _ := artifact_matrix(artifact, f32, 3, 2)
	integers, _ := artifact_matrix(artifact, i32, 2, 2)
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	if boolean == 0 || f32 == 0 || square == 0 || wide == 0 || tall == 0 || integers == 0 || one.constant == 0 {
		return
	}
	whole := source.Span{1, 5, 11}
	op_span := source.Span{1, 8, 9}
	live_span := source.Span{1, 5, 6}
	lit_span := source.Span{1, 10, 11}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, span, whole, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, span, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	add_diagnostics: operator_case
	add, add_found, add_error := binary(artifact, .Add, {type = square}, {type = square}, boolean, op_span, whole, live_span, lit_span, "a", "b", &add_diagnostics)
	testing.expect_value(t, add_error, Error.None)
	testing.expect_value(t, add_found, 0)
	testing.expect_value(t, add.type, square)
	mismatch_diagnostics: operator_case
	_, mismatch_found, mismatch_error := binary(artifact, .Add, {type = square}, {type = wide}, boolean, op_span, whole, live_span, lit_span, "a", "b", &mismatch_diagnostics)
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_found, 1)
	testing.expect_value(t, mismatch_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Mismatched types in binary matrix expression 'a' for operator '+' : 'matrix[2, 2]f32' vs 'matrix[2, 3]f32'")
	testing.expect_value(t, mismatch_diagnostics.messages[0].primary.start, u64(8))
	testing.expect_value(t, mismatch_diagnostics.messages[0].primary.end, u64(8))
	mul_diagnostics: operator_case
	mul, mul_found, mul_error := binary(artifact, .Mul, {type = wide}, {type = tall}, boolean, op_span, whole, live_span, lit_span, "a", "b", &mul_diagnostics)
	testing.expect_value(t, mul_error, Error.None)
	testing.expect_value(t, mul_found, 0)
	mul_info, _ := type_info(artifact, mul.type)
	testing.expect(t, mul_info.kind == .Matrix)
	testing.expect_value(t, mul_info.rows, u64(2))
	testing.expect_value(t, mul_info.cols, u64(2))
	div_diagnostics: operator_case
	_, div_found, div_error := binary(artifact, .Quo, {type = square}, {type = square}, boolean, op_span, whole, live_span, lit_span, "a", "b", &div_diagnostics)
	testing.expect_value(t, div_error, Error.None)
	testing.expect_value(t, div_found, 1)
	testing.expect_value(t, div_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, div_diagnostics.messages[0].message, "Operator '/' is not allowed with matrix types")
	scalar_diagnostics: operator_case
	scaled, scaled_found, scaled_error := binary(artifact, .Add, {type = square}, one, boolean, op_span, whole, live_span, lit_span, "a", "1", &scalar_diagnostics)
	testing.expect_value(t, scaled_error, Error.None)
	testing.expect_value(t, scaled_found, 0)
	testing.expect_value(t, scaled.type, square)
	band_diagnostics: operator_case
	banded, banded_found, banded_error := binary(artifact, .Bit_And, {type = integers}, {type = integers}, boolean, op_span, whole, live_span, lit_span, "a", "b", &band_diagnostics)
	testing.expect_value(t, banded_error, Error.None)
	testing.expect_value(t, banded_found, 0)
	testing.expect_value(t, banded.type, integers)
	float_band_diagnostics: operator_case
	_, float_band_found, float_band_error := binary(artifact, .Bit_And, {type = square}, {type = square}, boolean, op_span, whole, live_span, lit_span, "a", "b", &float_band_diagnostics)
	testing.expect_value(t, float_band_error, Error.None)
	testing.expect_value(t, float_band_found, 1)
	testing.expect_value(t, float_band_diagnostics.messages[0].message, "Operator '&' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_accept_matrix_unary :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	i32, _ := artifact_integer(artifact, true, 32)
	square, _ := artifact_matrix(artifact, f32, 2, 2)
	integers, _ := artifact_matrix(artifact, i32, 2, 2)
	if f32 == 0 || square == 0 || integers == 0 {
		return
	}
	neg_diagnostics: operator_case
	neg, neg_found, neg_error := check_unary(artifact, .Neg, {type = square}, {1, 8, 10}, "a", operator_description(), context.allocator, neg_diagnostics.messages[:], neg_diagnostics.labels[:], neg_diagnostics.text[:])
	testing.expect_value(t, neg_error, Error.None)
	testing.expect_value(t, neg_found, 0)
	testing.expect_value(t, neg.type, square)
	complement_diagnostics: operator_case
	complemented, complement_found, complement_error := check_unary(artifact, .Complement, {type = integers}, {1, 8, 10}, "a", operator_description(), context.allocator, complement_diagnostics.messages[:], complement_diagnostics.labels[:], complement_diagnostics.text[:])
	testing.expect_value(t, complement_error, Error.None)
	testing.expect_value(t, complement_found, 0)
	testing.expect_value(t, complemented.type, integers)
	float_complement_diagnostics: operator_case
	_, float_complement_found, float_complement_error := check_unary(artifact, .Complement, {type = square}, {1, 8, 10}, "a", operator_description(), context.allocator, float_complement_diagnostics.messages[:], float_complement_diagnostics.labels[:], float_complement_diagnostics.text[:])
	testing.expect_value(t, float_complement_error, Error.None)
	testing.expect_value(t, float_complement_found, 1)
	testing.expect_value(t, float_complement_diagnostics.messages[0].code, "SEM010")
	testing.expect_value(t, float_complement_diagnostics.messages[0].message, "Operator '~' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
operators_accept_fixed_arrays :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32, _ := artifact_integer(artifact, true, 32)
	f32, _ := artifact_float(artifact, 32)
	three_ints, _ := artifact_array(artifact, i32, 3)
	three_floats, _ := artifact_array(artifact, f32, 3)
	two_ints, _ := artifact_array(artifact, i32, 2)
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	if boolean == 0 || i32 == 0 || f32 == 0 || three_ints == 0 || three_floats == 0 || two_ints == 0 || one.constant == 0 {
		return
	}
	whole := source.Span{1, 5, 11}
	op_span := source.Span{1, 8, 9}
	live_span := source.Span{1, 5, 6}
	lit_span := source.Span{1, 10, 11}
	binary :: proc(artifact: Artifact, op: Binary_Op, lhs, rhs: Operand, boolean: Type_ID, span, whole, lhs_span, rhs_span: source.Span, lhs_spelling, rhs_spelling: string, diagnostics: ^operator_case) -> (Operand, int, Error) {
		return check_binary_wide(artifact, op, lhs, rhs, boolean, span, whole, lhs_span, rhs_span, lhs_spelling, rhs_spelling, operator_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	}
	add_diagnostics: operator_case
	add, add_found, add_error := binary(artifact, .Add, {type = three_ints}, {type = three_ints}, boolean, op_span, whole, live_span, lit_span, "x", "y", &add_diagnostics)
	testing.expect_value(t, add_error, Error.None)
	testing.expect_value(t, add_found, 0)
	testing.expect_value(t, add.type, three_ints)
	quo_diagnostics: operator_case
	quo, quo_found, quo_error := binary(artifact, .Quo, {type = three_floats}, {type = three_floats}, boolean, op_span, whole, live_span, lit_span, "x", "y", &quo_diagnostics)
	testing.expect_value(t, quo_error, Error.None)
	testing.expect_value(t, quo_found, 0)
	testing.expect_value(t, quo.type, three_floats)
	mismatch_diagnostics: operator_case
	_, mismatch_found, mismatch_error := binary(artifact, .Add, {type = three_ints}, {type = two_ints}, boolean, op_span, whole, live_span, lit_span, "x", "y", &mismatch_diagnostics)
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_found, 1)
	testing.expect_value(t, mismatch_diagnostics.messages[0].code, "SEM009")
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Mismatched types in binary expression 'x + y' : '[3]i32' vs '[2]i32'")
	scalar_diagnostics: operator_case
	scaled, scaled_found, scaled_error := binary(artifact, .Mul, {type = three_ints}, one, boolean, op_span, whole, live_span, lit_span, "x", "1", &scalar_diagnostics)
	testing.expect_value(t, scaled_error, Error.None)
	testing.expect_value(t, scaled_found, 0)
	testing.expect_value(t, scaled.type, three_ints)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
