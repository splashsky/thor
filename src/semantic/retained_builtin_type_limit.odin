package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_builtin_type_limit :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, type: Type_ID, count: int) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	underlying, error := retained_underlying_type(data.artifact, type)
	if error != .None {return {}, error}
	info, info_error := type_info(data.artifact, underlying)
	if info_error != .None {return {}, info_error}
	destination: Exact_Type
	if info.kind == .Enum {
		if !info.retained_enum || !info.enum_complete || info.enum_min == 0 || info.enum_max == 0 {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	} else {
		basic, basic_error := retained_underlying_basic(data.artifact, type)
		if basic_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if basic_error != .None {return {}, basic_error}
		if basic.untyped != .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
		class, class_error := retained_value_class(data.artifact, type)
		if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if class_error != .None {return {}, class_error}
		if class == .Bool || class == .Complex || class == .Quaternion || class == .Pointer {
			original, original_error := retained_basic_info(data.artifact, type)
			if original_error != .None || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
			domain := retained_basic_spelling(original)
			if domain == "" {return {}, retained_uncovered_builtin(input, id, report)}
			name := "min" if id == Builtin_ID(Builtin_Kind.Min) else "max"
			buffer: [192]u8
			at := copy(buffer[:], "Expected an ordered numeric type to '")
			at += copy(buffer[at:], name)
			at += copy(buffer[at:], "', got '")
			if len(domain) > len(buffer) - at - 1 {return {}, retained_uncovered_builtin(input, id, report)}
			at += copy(buffer[at:], domain)
			at += copy(buffer[at:], "'")
			finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
				return {}, diagnostic_error
			}
			return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		destination, error = retained_exact_destination(input.description, basic.typed)
		if error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
		if error != .None {return {}, error}
		if destination.kind != .Int && destination.kind != .Uint && destination.kind != .Rune &&
		   destination.kind != .Float && destination.kind != .String && destination.kind != .String16 {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	is_max := id == Builtin_ID(Builtin_Kind.Max)
	if count != 1 {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		name := "min" if !is_max else "max"
		digits: [32]u8
		number := render_u64(u64(count), digits[:])
		buffer: [128]u8
		at := copy(buffer[:], "If '")
		at += copy(buffer[at:], name)
		at += copy(buffer[at:], "' gets a type, only 1 arguments is allowed, got ")
		at += copy(buffer[at:], number)
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
			return {}, diagnostic_error
		}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if destination.kind == .String || destination.kind == .String16 {
		original, original_error := retained_basic_info(data.artifact, type)
		if original_error != .None || input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		domain := retained_basic_spelling(original)
		if domain == "" {return {}, retained_uncovered_builtin(input, id, report)}
		name := "min" if !is_max else "max"
		buffer: [192]u8
		at := copy(buffer[:], "Invalid type for '")
		at += copy(buffer[at:], name)
		at += copy(buffer[at:], "', got ")
		if len(domain) > len(buffer) - at {return {}, retained_uncovered_builtin(input, id, report)}
		at += copy(buffer[at:], domain)
		finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = node.span, message = string(buffer[:at])}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
			return {}, diagnostic_error
		}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	value: Exact_Value
	if info.kind == .Enum {
		constant := info.enum_max if is_max else info.enum_min
		text, text_error := constant_text(data.artifact, constant)
		if text_error != .None {return {}, text_error}
		value = {kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
	} else if destination.kind == .Float {
		number: f64
		switch destination.size_bytes {
		case 2: number = 65504
		case 4: number = f64(transmute(f32)u32(0x7f7f_ffff))
		case 8: number = transmute(f64)u64(0x7fef_ffff_ffff_ffff)
		case: return {}, retained_uncovered_builtin(input, id, report)
		}
		if !is_max {number = -number}
		value = {kind = .Float, components = {{kind = .Float, float = number}, {}, {}, {}}}
	} else {
		if destination.size_bytes == 0 || destination.size_bytes > 16 {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
		one := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1"}, {}, {}, {}}}
		signed := destination.kind != .Uint
		if !is_max && !signed {
			value = zero
		} else {
			bits := u64(destination.size_bytes) * 8
			if signed {bits -= 1}
			digits: [32]u8
			shift := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = render_u64(bits, digits[:])}, {}, {}, {}}}
			power_buffer: [64]u8
			power, power_error := exact_binary(.Shl, one, shift, {}, power_buffer[:], input.scratch)
			if power_error != .None {return {}, power_error}
			result_buffer: [64]u8
			if is_max {
				value, error = exact_binary(.Sub, power, one, {}, result_buffer[:], input.scratch)
			} else {
				value, error = exact_unary(.Negate, power, {}, result_buffer[:], input.scratch)
			}
			if error != .None {return {}, error}
			exact, store_error := retained_store_exact(data, 0, value)
			if store_error != .None {return {}, store_error}
			return Retained_Operand{mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
		}
	}
	exact, store_error := retained_store_exact(data, 0, value)
	if store_error != .None {return {}, store_error}
	return Retained_Operand{mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
}
