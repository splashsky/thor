package semantic

import "core:mem"

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_is_bit_count :: proc "contextless" (id: Builtin_ID) -> bool {
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Count_Ones, .Intrinsic_Count_Zeros, .Intrinsic_Count_Trailing_Zeros,
	     .Intrinsic_Count_Leading_Zeros, .Intrinsic_Count_Trailing_Ones,
	     .Intrinsic_Count_Leading_Ones, .Intrinsic_Reverse_Bits:
		return true
	}
	return false
}

@(private="package")
retained_builtin_bit_count :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch operand.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	info, info_error := type_info(data.artifact, operand.type)
	if info_error != .None {return {}, info_error}
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return {}, base_error}
	base_info, base_info_error := type_info(data.artifact, base)
	if base_info_error != .None {return {}, base_info_error}
	if base_info.kind == .Enum || base_info.kind == .Bit_Set {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, operand.type, &path, 0) ||
		   operand.mode == .Constant && id != Builtin_ID(Builtin_Kind.Intrinsic_Reverse_Bits) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		return Retained_Operand{mode = .Value, type = operand.type, provenance = {input.node, node.span}}, .None
	}
	if info.kind == .SIMD {
		class, class_error := retained_value_class(data.artifact, info.elem_a)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class_error != .None {return {}, class_error}
		if class == .Float {return retained_builtin_bit_type_error(input, id, report, node, operand, true)}
		if class != .Integer && class != .Bool || operand.mode == .Constant {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		return Retained_Operand{mode = .Value, type = operand.type, provenance = {input.node, node.span}}, .None
	}
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if class == .Float {return retained_builtin_bit_type_error(input, id, report, node, operand, false)}
	if class != .Integer && class != .Bool {return {}, retained_uncovered_builtin(input, id, report)}
	type, default_error := retained_default_type(data.artifact, operand.type)
	if default_error != .None {return {}, default_error}
	result := Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}
	if operand.mode != .Constant || class != .Integer || id == Builtin_ID(Builtin_Kind.Intrinsic_Reverse_Bits) {
		return result, .None
	}

	converted, convert_error := retained_convert_to_typed(nested, operand, type)
	if convert_error == .Invalid_Kind || convert_error == .Invalid_Value ||
	   convert_error == .Overflow || convert_error == .Truncates {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if convert_error != .None {return {}, convert_error}
	if converted.exact == 0 || u64(converted.exact) > u64(len(data.values)) {return {}, .Invalid_Constant}
	value := data.values[int(converted.exact) - 1].value
	if value.kind != .Integer || value.components[0].kind != .Integer {return {}, retained_uncovered_builtin(input, id, report)}
	if !target.valid_description(input.description) {return {}, .Invalid_Value}
	size, _, extent_error := retained_type_extent(data.artifact, type, input.description)
	if extent_error == .Invalid_Kind || extent_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
	if extent_error != .None {return {}, extent_error}
	if size != 1 && size != 2 && size != 4 && size != 8 && size != 16 {return {}, retained_uncovered_builtin(input, id, report)}
	bytes: [16]u8
	text := value.components[0].text
	if len(text) > 0 && text[0] == '-' {text = text[1:]}
	if len(text) == 0 {return {}, .Invalid_Constant}
	for digit in text {
		if digit < '0' || digit > '9' {return {}, .Invalid_Constant}
		carry := int(digit - '0')
		for i in 0..<int(size) {
			n := int(bytes[i])*10 + carry
			bytes[i], carry = u8(n % 256), n / 256
		}
		if carry != 0 {return {}, retained_uncovered_builtin(input, id, report)}
	}
	total := int(size) * 8
	count := 0
	leading := id == Builtin_ID(Builtin_Kind.Intrinsic_Count_Leading_Zeros) ||
	           id == Builtin_ID(Builtin_Kind.Intrinsic_Count_Leading_Ones)
	zeros := id == Builtin_ID(Builtin_Kind.Intrinsic_Count_Zeros) ||
	         id == Builtin_ID(Builtin_Kind.Intrinsic_Count_Trailing_Zeros) ||
	         id == Builtin_ID(Builtin_Kind.Intrinsic_Count_Leading_Zeros)
	all := id == Builtin_ID(Builtin_Kind.Intrinsic_Count_Ones) || id == Builtin_ID(Builtin_Kind.Intrinsic_Count_Zeros)
	for bit in 0..<total {
		index := total - bit - 1 if leading else bit
		set := bytes[index / 8] & (u8(1) << uint(index % 8)) != 0
		if set != zeros {count += 1} else if !all {break}
	}
	digits: [32]u8
	folded := render_u64(u64(count), digits[:])
	result.exact, error = retained_store_exact(data, 0, {
		kind = .Integer, components = {{kind = .Integer, text = folded}, {}, {}, {}},
	})
	if error != .None {return {}, error}
	result.mode = .Constant
	return result, .None
}

@(private="package")
retained_builtin_bit_type_error :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, operand: Retained_Operand, simd: bool) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	name := ""
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Count_Ones: name = "count_ones"
	case .Intrinsic_Count_Zeros: name = "count_zeros"
	case .Intrinsic_Count_Leading_Zeros: name = "count_leading_zeros"
	case .Intrinsic_Count_Trailing_Zeros: name = "count_trailing_zeros"
	case .Intrinsic_Count_Leading_Ones: name = "count_leading_ones"
	case .Intrinsic_Count_Trailing_Ones: name = "count_trailing_ones"
	case .Intrinsic_Reverse_Bits: name = "reverse_bits"
	case .Intrinsic_Byte_Swap: name = "byte_swap"
	case: return {}, .Invalid_Value
	}
	data := (^Retained_Checker_Data)(input.checker)
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	type_name, rendered := render_member_type(data.artifact, operand.type, input.description, mem.dynamic_arena_allocator(&arena))
	if !rendered {return {}, retained_uncovered_builtin(input, id, report)}
	if len(type_name) > max(int) - 256 {return {}, .Too_Large}
	buffer := make([]u8, len(type_name) + 256, input.scratch)
	if buffer == nil {return {}, .Allocation_Failed}
	defer delete(buffer, input.scratch)
	at := copy(buffer, "#simd values passed to '" if simd else "Values passed to '")
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], "' must have an element of an integer-like type (integer, boolean, enum, bit_set), got " if simd else
	                           "' must be an integer-like type (integer, boolean, enum, bit_set), got ")
	at += copy(buffer[at:], type_name)
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM013", severity = .Error, primary = operand.provenance.span, message = string(buffer[:at]),
	}); error != .None {return {}, error}
	type, error := retained_default_type(data.artifact, operand.type)
	if error != .None {return {}, error}
	return Retained_Operand{mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}
