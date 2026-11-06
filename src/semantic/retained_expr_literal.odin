package semantic

import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_literal_grow_buffer :: proc(buffer: ^[]u8, limit: int, scratch: mem.Allocator) -> Error {
	if len(buffer^) >= limit {return .Too_Small}
	capacity := limit if len(buffer^) > limit / 2 else 2 * len(buffer^)
	grown := make([]u8, capacity, scratch)
	if grown == nil {return .Allocation_Failed}
	delete(buffer^, scratch)
	buffer^ = grown
	return .None
}

@(private="package")
retained_expr_literal :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Literal_Expression || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, node.tokens.start)
	if token_error != .None || token.span != node.span {return {}, .Invalid_Value}
	if token.kind == .Undefined {
		data := (^Retained_Checker_Data)(input.checker)
		type, type_error := retained_untyped_basic(data.artifact, .Uninit)
		if type_error != .None {return {}, type_error}
		return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
	}
	exact, exact_error := retained_literal_exact(input, report)
	if exact_error != .None {return {}, exact_error}
	data := (^Retained_Checker_Data)(input.checker)
	value := data.values[int(exact) - 1].value
	untyped: Retained_Untyped_Kind
	if token.kind == .Rune {
		untyped = .Rune
	} else {
		#partial switch value.kind {
		case .Integer:    untyped = .Integer
		case .Rational, .Float: untyped = .Float
		case .Complex:    untyped = .Complex
		case .Quaternion: untyped = .Quaternion
		case .String:     untyped = .String
		case: return {}, .Invalid_Value
		}
	}
	type, type_error := retained_untyped_basic(data.artifact, untyped)
	if type_error != .None {return {}, type_error}
	return Retained_Operand{
		mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span},
	}, .None
}

@(private="package", require_results)
retained_literal_exact :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Exact_ID, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return 0, error}
	if node.kind != .Literal_Expression || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
		return 0, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, node.tokens.start)
	view, view_error := source.view(input.snapshot)
	if token_error != .None || view_error != .None || token.span != node.span ||
	   token.span.end < token.span.start || token.span.end > u64(len(view.text)) {
		return 0, .Invalid_Value
	}
	digits := make([]u8, max(1, int(token.span.end - token.span.start)), input.scratch)
	if digits == nil {return 0, .Allocation_Failed}
	defer if digits != nil {delete(digits, input.scratch)}
	limit := max(1, len(view.text))
	data := (^Retained_Checker_Data)(input.checker)
	#partial switch token.kind {
	case .Integer, .Float, .Imaginary:
		if input.number_reader.decode == nil {return 0, .Invalid_Value}
		number, numeric, decode_error := input.number_reader.decode(input.number_reader.user_data, token, digits)
		for decode_error == .Too_Small && len(digits) < limit {
			if grow_error := retained_literal_grow_buffer(&digits, limit, input.scratch); grow_error != .None {
				return 0, grow_error
			}
			number, numeric, decode_error = input.number_reader.decode(input.number_reader.user_data, token, digits)
		}
		if decode_error != .None {return 0, decode_error}
		if !numeric {return 0, .Invalid_Value}
		has_decimal_point := false
		for byte in view.text[int(token.span.start):int(token.span.end)] {
			if byte == '.' {has_decimal_point = true; break}
		}
		if number.kind == .Decimal && number.imaginary == .None {
			supported, exponent_error := exact_decimal_exponent_supported(number, has_decimal_point)
			if exponent_error != .None {return 0, exponent_error}
			if !supported {return 0, retained_uncovered_node(input, report)}
		}
		capacity := max(16, int(token.span.end - token.span.start))
		for {
			output := make([]u8, capacity, input.scratch)
			if output == nil {return 0, .Allocation_Failed}
			value, value_error := exact_number(number, has_decimal_point, output, input.scratch)
			if value_error == .None {
				id, store_error := retained_store_exact(data, 0, value)
				delete(output, input.scratch)
				return id, store_error
			}
			delete(output, input.scratch)
			if value_error != .Too_Small {return 0, value_error}
			if capacity > max(int) / 2 {return 0, .Too_Large}
			capacity *= 2
		}
	case .Rune, .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
		if input.text_reader.decode == nil {return 0, .Invalid_Value}
		decoded, is_text, decode_error := input.text_reader.decode(input.text_reader.user_data, token, digits)
		for decode_error == .Too_Small && len(digits) < limit {
			if grow_error := retained_literal_grow_buffer(&digits, limit, input.scratch); grow_error != .None {
				return 0, grow_error
			}
			decoded, is_text, decode_error = input.text_reader.decode(input.text_reader.user_data, token, digits)
		}
		if decode_error != .None {return 0, decode_error}
		if !is_text || decoded.has_errors || decoded.byte_count < 0 || decoded.byte_count > len(digits) {
			return 0, .Invalid_Value
		}
		value := exact_string(string(digits[:decoded.byte_count]))
		if token.kind == .Rune {
			output: [16]u8
			value, error = exact_rune(decoded.rune_value, output[:])
			if error != .None {return 0, error}
			return retained_store_exact(data, 0, value)
		}
		return retained_store_exact(data, 0, value)
	case:
		return 0, .Invalid_Value
	}
}
