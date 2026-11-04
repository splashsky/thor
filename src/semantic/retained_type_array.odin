package semantic

import "../target"
import "core:mem"

@(private="package")
retained_array_count_proven :: proc "contextless" (count: u64) -> bool {
	return count < 1 << 15
}

@(private="package", require_results)
retained_enumerated_array :: proc(artifact: Artifact, element, index: Type_ID, scratch: mem.Allocator, sparse := false) -> (Type_ID, Error) {
	if scratch.procedure == nil {return 0, .Invalid_Allocator}
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if element == 0 || u64(element) > u64(len(data.types)) {return 0, .Invalid_Type}
	base, valid := retained_enum_underlying(data, index)
	if !valid {return 0, .Invalid_Type}
	info := data.types[int(base) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return 0, .Invalid_Kind}
	count := u64(0)
	if info.enum_min != 0 {
		if u64(info.enum_min) > u64(len(data.constants)) || info.enum_max == 0 ||
		   u64(info.enum_max) > u64(len(data.constants)) {return 0, .Invalid_Value}
		minimum := data.constants[int(info.enum_min) - 1]
		maximum := data.constants[int(info.enum_max) - 1]
		low := pool_text(data, minimum.text_off, minimum.text_len)
		high := pool_text(data, maximum.text_off, maximum.text_len)
		count, error = range_width(high, low, false, scratch)
		if error != .None {return 0, error}
		if count > u64(max(i64)) {return 0, .Overflow}
		if !retained_array_count_proven(count) {return 0, .Uncovered_Construct}
	}
	fields := u64(0)
	for value in data.enum_values {
		if value.owner == base {fields += 1}
	}
	if !sparse && count > fields {return 0, .Invalid_Value}
	return append_type(data, Type_Info{
		kind = .Enumerated_Array, elem_a = element, elem_b = index, count = count,
		retained_enum_array_sparse = sparse,
	})
}

@(private="package", require_results)
retained_array_count :: proc(input: Retained_Check_Input, operand: Retained_Operand) -> (u64, bool, Error) {
	if input.checker == nil || input.scratch.procedure == nil {return 0, false, .Invalid_Value}
	if operand.mode != .Constant || operand.type == 0 || operand.exact == 0 {
		return 0, false, .None
	}
	data := (^Retained_Checker_Data)(input.checker)
	if u64(operand.exact) > u64(len(data.values)) {return 0, false, .Invalid_Constant}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, false, artifact_error}
	current := operand.type
	integer_type := false
	for _ in 0..=len(artifact.types) {
		id, identity_error := type_identity(data.artifact, current)
		if identity_error != .None {return 0, false, identity_error}
		info := artifact.types[int(id) - 1]
		if info.kind == .Distinct || info.kind == .Enum {
			if info.elem_a == 0 {return 0, false, .None}
			current = info.elem_a
			continue
		}
		if info.kind == .Basic && info.basic.untyped != .Invalid {
			integer_type = info.basic.untyped == .Integer || info.basic.untyped == .Rune ||
			               info.basic.untyped == .Float
		} else {
			kind := retained_legacy_basic(info)
			integer_type = kind >= target.Basic_Kind.I8 && kind <= .Uintptr ||
			               kind >= .I16le && kind <= .U128be
		}
		break
	}
	if !integer_type {return 0, false, .None}
	value := data.values[int(operand.exact) - 1].value
	if value.kind != .Integer && value.kind != .Rational && value.kind != .Float {
		return 0, false, .None
	}
	buffer: [32]u8
	converted, convert_error := exact_convert(value, {kind = .Uint, size_bytes = 8}, buffer[:], input.scratch)
	if convert_error == .Invalid_Value || convert_error == .Truncates || convert_error == .Overflow {
		return 0, false, .None
	}
	if convert_error != .None {return 0, false, convert_error}
	count, count_error := const_to_integer(converted.components[0].text, false, 64, input.description, input.scratch)
	if count_error != .None {return 0, false, count_error}
	if count > u64(max(i64)) {return 0, false, .None}
	return count, true, .None
}
