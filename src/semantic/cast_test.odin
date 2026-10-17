package semantic

import "../diagnostic"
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
	fits, _, fits_error := check_cast(artifact, i32, Operand{constant = operator_const(t, artifact, 0, "300")}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, fits_error, Error.None)
	testing.expect_value(t, fits.type, i32)
	testing.expect_value(t, operator_text(t, artifact, fits.constant), "300")
	wide_diagnostics: cast_case
	_, wide_found, wide_error := check_cast(artifact, u8, Operand{constant = operator_const(t, artifact, 0, "300")}, {}, cast_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Cannot cast '300' as 'u8' from 'untyped integer'.")
	typed_wide := Operand{type = i32, constant = operator_const(t, artifact, i32, "300")}
	typed_diagnostics: cast_case
	_, typed_found, typed_error := check_cast(artifact, u8, typed_wide, {}, cast_description(), scratch, typed_diagnostics.messages[:], typed_diagnostics.labels[:], typed_diagnostics.text[:])
	testing.expect_value(t, typed_error, Error.None)
	testing.expect_value(t, typed_found, 1)
	testing.expect_value(t, typed_diagnostics.messages[0].message, "Cannot cast '300' as 'u8' from 'i32'.")
	truthy, _, truthy_error := check_cast(artifact, i32, Operand{constant = operator_bool_const(t, artifact, 0, true)}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, truthy_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, truthy.constant), "1")
	fraction_diagnostics: cast_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	_, fraction_found, fraction_error := check_cast(artifact, i32, Operand{constant = half}, {}, cast_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, fraction_diagnostics.messages[0].message, "Cannot cast '3/2' as 'i32' from 'untyped float'.")
	pair, _ := artifact_constant_rational(artifact, 0, "20/10")
	entire, _, entire_error := check_cast(artifact, i32, Operand{constant = pair}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, entire_error, Error.None)
	testing.expect_value(t, entire.type, i32)
	flowing := Operand{type = i32}
	runtime_diagnostics: cast_case
	runtime, _, runtime_error := check_cast(artifact, u8, flowing, {}, cast_description(), scratch, runtime_diagnostics.messages[:], runtime_diagnostics.labels[:], runtime_diagnostics.text[:])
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
	seven, _, seven_error := check_cast(artifact, f32, Operand{constant = operator_const(t, artifact, 0, "7")}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, seven_error, Error.None)
	testing.expect_value(t, seven.type, f32)
	seven_info, _ := constant_info(artifact, seven.constant)
	testing.expect_value(t, seven_info.kind, Constant_Kind.Float_Bits)
	testing.expect_value(t, seven_info.payload, u64(0x40E00000))
	wide_diagnostics: cast_case
	_, wide_found, wide_error := check_cast(artifact, f32, Operand{constant = operator_const(t, artifact, 0, "1000000000000000000000000000000000000000")}, {}, cast_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM013")
	half_bits, _ := artifact_constant_bits(artifact, f32, 32, 0x40F00000)
	half_diagnostics: cast_case
	_, half_found, half_error := check_cast(artifact, i32, Operand{type = f32, constant = half_bits}, {}, cast_description(), scratch, half_diagnostics.messages[:], half_diagnostics.labels[:], half_diagnostics.text[:])
	testing.expect_value(t, half_error, Error.None)
	testing.expect_value(t, half_found, 1)
	testing.expect_value(t, half_diagnostics.messages[0].message, "Cannot cast '15/2' as 'i32' from 'f32'.")
	whole_bits, _ := artifact_constant_bits(artifact, f32, 32, 0x40E00000)
	whole, _, whole_error := check_cast(artifact, i32, Operand{type = f32, constant = whole_bits}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, whole_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, whole.constant), "7")
	widened, _, widened_error := check_cast(artifact, f64, Operand{type = f32, constant = half_bits}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, widened_error, Error.None)
	widened_info, _ := constant_info(artifact, widened.constant)
	testing.expect_value(t, widened_info.payload, u64(0x401E000000000000))
	nan_bits, _ := artifact_constant_bits(artifact, f32, 32, 0x7FC00000)
	nan_diagnostics: cast_case
	_, nan_found, nan_error := check_cast(artifact, i32, Operand{type = f32, constant = nan_bits}, {}, cast_description(), scratch, nan_diagnostics.messages[:], nan_diagnostics.labels[:], nan_diagnostics.text[:])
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
	held, _, held_error := check_cast(artifact, boolean, Operand{constant = operator_bool_const(t, artifact, 0, true)}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, held_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, held.constant), "true")
	number_diagnostics: cast_case
	_, number_found, number_error := check_cast(artifact, boolean, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, cast_description(), scratch, number_diagnostics.messages[:], number_diagnostics.labels[:], number_diagnostics.text[:])
	testing.expect_value(t, number_error, Error.None)
	testing.expect_value(t, number_found, 1)
	testing.expect_value(t, number_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, number_diagnostics.messages[0].message, "Cannot cast '1' as 'bool' from 'untyped integer'.")
	runtime_truth, _, runtime_error := check_cast(artifact, boolean, Operand{type = i32}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, runtime_error, Error.None)
	testing.expect_value(t, runtime_truth.type, boolean)
	word, _, word_error := check_cast(artifact, string_type, Operand{constant = operator_string_const(t, artifact, 0, "hi")}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, operator_text(t, artifact, word.constant), "hi")
	u8 := operator_int(t, artifact, false, 8)
	bytes, _ := artifact_slice(artifact, u8)
	view, _, view_error := check_cast(artifact, string_type, Operand{type = bytes}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, view_error, Error.None)
	testing.expect_value(t, view.type, string_type)
	back_diagnostics: cast_case
	_, back_found, back_error := check_cast(artifact, bytes, Operand{type = string_type}, {}, cast_description(), scratch, back_diagnostics.messages[:], back_diagnostics.labels[:], back_diagnostics.text[:])
	testing.expect_value(t, back_error, Error.None)
	testing.expect_value(t, back_found, 1)
	testing.expect_value(t, back_diagnostics.messages[0].code, "SEM013")
	variant, _, variant_error := check_cast(artifact, color, Operand{constant = operator_const(t, artifact, 0, "5")}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, variant_error, Error.None)
	testing.expect_value(t, variant.type, color)
	testing.expect_value(t, operator_text(t, artifact, variant.constant), "5")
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
	uintptr_type, _ := artifact_integer(artifact, false, 0)
	pointer, _ := artifact_pointer(artifact, node)
	other, _ := artifact_pointer(artifact, i32)
	if node == 0 || i32 == 0 || int_type == 0 || uintptr_type == 0 || pointer == 0 || other == 0 {
		return
	}
	diagnostics: cast_case
	address, _, address_error := check_cast(artifact, uintptr_type, Operand{type = pointer}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, address_error, Error.None)
	testing.expect_value(t, address.type, uintptr_type)
	back, _, back_error := check_cast(artifact, pointer, Operand{type = uintptr_type}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, back_error, Error.None)
	testing.expect_value(t, back.type, pointer)
	across, _, across_error := check_cast(artifact, other, Operand{type = pointer}, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, across_error, Error.None)
	testing.expect_value(t, across.type, other)
	signed_diagnostics: cast_case
	_, signed_found, signed_error := check_cast(artifact, int_type, Operand{type = pointer}, {}, cast_description(), scratch, signed_diagnostics.messages[:], signed_diagnostics.labels[:], signed_diagnostics.text[:])
	testing.expect_value(t, signed_error, Error.None)
	testing.expect_value(t, signed_found, 1)
	testing.expect_value(t, signed_diagnostics.messages[0].code, "SEM013")
	testing.expect_value(t, signed_diagnostics.messages[0].message, "Cannot cast value as 'int' from 'the operand type'.")
	number_diagnostics: cast_case
	_, number_found, number_error := check_cast(artifact, pointer, Operand{type = i32}, {}, cast_description(), scratch, number_diagnostics.messages[:], number_diagnostics.labels[:], number_diagnostics.text[:])
	testing.expect_value(t, number_error, Error.None)
	testing.expect_value(t, number_found, 1)
	testing.expect_value(t, number_diagnostics.messages[0].message, "Cannot cast value as 'the operand type' from 'i32'.")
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
	reinterpreted, _, reinterpret_error := check_transmute(artifact, f32, bits, prims, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, reinterpret_error, Error.None)
	testing.expect_value(t, reinterpreted.type, f32)
	testing.expect_value(t, reinterpreted.constant, Constant_ID(0))
	size_diagnostics: cast_case
	_, size_found, size_error := check_transmute(artifact, i64, bits, prims, {}, cast_description(), scratch, size_diagnostics.messages[:], size_diagnostics.labels[:], size_diagnostics.text[:])
	testing.expect_value(t, size_error, Error.None)
	testing.expect_value(t, size_found, 1)
	testing.expect_value(t, size_diagnostics.messages[0].code, "SEM014")
	testing.expect_value(t, size_diagnostics.messages[0].message, "Transmuted types must have equal size, got 4 vs 8 bytes.")
	naked_diagnostics: cast_case
	_, naked_found, naked_error := check_transmute(artifact, f32, Operand{constant = operator_const(t, artifact, 0, "1")}, prims, {}, cast_description(), scratch, naked_diagnostics.messages[:], naked_diagnostics.labels[:], naked_diagnostics.text[:])
	testing.expect_value(t, naked_error, Error.None)
	testing.expect_value(t, naked_found, 1)
	testing.expect_value(t, naked_diagnostics.messages[0].message, "Cannot transmute untyped value '1'.")
	word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "0123456789abcdef")}
	header, _, header_error := check_transmute(artifact, wide, word, prims, {}, cast_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, header_error, Error.None)
	testing.expect_value(t, header.type, wide)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
