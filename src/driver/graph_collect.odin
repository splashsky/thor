package driver

import "../literal"
import "../semantic"
import "../syntax"

@(private="package")
graph_decode_text_literal :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (string, bool, semantic.Error) {
	bundle := (^Check_Bundle)(user_data)
	if bundle == nil || token.synthetic || int(token.origin) >= bundle.front_raw_count {
		return "", false, .Invalid_Value
	}
	raw := bundle.front_raw[int(token.origin)]
	if raw.kind != token.kind || raw.span != token.span {
		return "", false, .Invalid_Value
	}
	#partial switch raw.kind {
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
	case:
		return "", false, .None
	}
	decoded, error := literal.decode_text(bundle.snapshot, raw, output)
	if error == .Insufficient_Buffer {return "", true, .Too_Small}
	if error != .None || decoded.has_errors {return "", false, .Invalid_Value}
	return string(output[:decoded.byte_count]), true, .None
}

@(private="package")
graph_decode_number_literal :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, semantic.Error) {
	bundle := (^Check_Bundle)(user_data)
	if bundle == nil || token.synthetic || int(token.origin) >= bundle.front_raw_count {
		return {}, false, .Invalid_Value
	}
	raw := bundle.front_raw[int(token.origin)]
	if raw.kind != token.kind || raw.span != token.span {
		return {}, false, .Invalid_Value
	}
	#partial switch raw.kind {
	case .Integer, .Float, .Imaginary:
	case:
		return {}, false, .None
	}
	decoded, error := literal.decode_number(bundle.snapshot, raw, output)
	if error == .Insufficient_Buffer {return {}, true, .Too_Small}
	if error != .None || decoded.has_errors {return {}, false, .Invalid_Value}
	return decoded.number, true, .None
}
