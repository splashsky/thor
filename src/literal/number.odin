package literal

import "../source"
import "../lexer"

@(private="package", require_results)
number_process :: proc(snapshot: source.Snapshot, token: lexer.Token, output: []u8, publish: bool) -> (Number_Result, Error) {
	text, error := token_text(snapshot, token)
	if error != .None {
		return {}, error
	}
	if token.kind != .Integer && token.kind != .Float && token.kind != .Imaginary {
		return {}, .Invalid_Token
	}
	result := Number_Result{number = Number{base = 10}}
	writer := Bytes{output = output, publish = publish}
	start, end := 0, len(text)
	if token.kind == .Imaginary {
		switch text[end - 1] {
		case 'i': result.number.imaginary = .I
		case 'j': result.number.imaginary = .J
		case 'k': result.number.imaginary = .K
		case: return {}, .Invalid_Token
		}
		end -= 1
	}
	if end >= 2 && text[0] == '0' {
		switch text[1] {
		case 'b': result.number.base, start = 2, 2
		case 'o': result.number.base, start = 8, 2
		case 'd': result.number.base, start = 10, 2
		case 'z': result.number.base, start = 12, 2
		case 'x': result.number.base, start = 16, 2
		case 'h': result.number.base, start, result.number.kind = 16, 2, .Bit_Pattern
		}
	}
	point, exponent := false, false
	coefficient_end := 0
	for position := start; position < end; position += 1 {
		c := text[position]
		if c == '_' {
			continue
		}
		if start == 0 && !exponent && c == '.' && !point {
			point = true
			result.number.kind = .Decimal
			continue
		}
		if start == 0 && !exponent && (c == 'e' || c == 'E') {
			exponent = true
			result.number.kind = .Decimal
			coefficient_end = writer.count
			if position + 1 < end && (text[position + 1] == '+' || text[position + 1] == '-') {
				position += 1
				result.number.exponent_negative = text[position] == '-'
			}
			continue
		}
		digit := digit_value(c)
		base := result.number.base if !exponent else 10
		if digit >= base {
			result.has_errors = true
			break
		}
		put(&writer, digit)
		if point && !exponent {
			result.number.fraction_digits += 1
		}
	}
	if !exponent {
		coefficient_end = writer.count
	}
	if coefficient_end == 0 || exponent && writer.count == coefficient_end {
		result.has_errors = true
	}
	if result.number.kind == .Bit_Pattern && writer.count != 4 && writer.count != 8 && writer.count != 16 {
		result.has_errors = true
	}
	if result.has_errors {
		if token.kind == .Imaginary {
			axis := result.number.imaginary
			result = {number = {kind = .Invalid_Imaginary_Magnitude, imaginary = axis}}
			return result, .None
		}
		result.number = {}
		message := "Syntax Error: Invalid integer literal"
		if token.kind == .Float {
			for c in text {
				if c == '.' || c == '-' {
					message = "Syntax Error: Invalid float literal"
					break
				}
			}
		}
		result.diagnostic = issue(token, "LIT001", message, "")
		result.diagnostic.primary.end = result.diagnostic.primary.start
		return result, .None
	}
	result.byte_count = writer.count
	if publish {
		result.number.digits = output[:coefficient_end]
		result.number.exponent_digits = output[coefficient_end:writer.count]
	}
	return result, .None
}

@(require_results)
measure_number :: proc(snapshot: source.Snapshot, token: lexer.Token) -> (Number_Result, Error) {
	return number_process(snapshot, token, nil, false)
}

@(require_results)
decode_number :: proc(snapshot: source.Snapshot, token: lexer.Token, output: []u8) -> (Number_Result, Error) {
	required, error := measure_number(snapshot, token)
	if error != .None || required.has_errors {
		return required, error
	}
	if required.number.kind == .Invalid_Imaginary_Magnitude {return required, .None}
	if len(output) < required.byte_count {
		return required, .Insufficient_Buffer
	}
	return number_process(snapshot, token, output, true)
}
