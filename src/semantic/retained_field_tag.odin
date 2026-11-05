package semantic

import "../syntax"
import "../source"

@(private="package")
Retained_Field_Tag :: struct {
	symbol: Symbol_ID,
	text_off: u32,
	text_len: u32,
	subtype: bool,
	owner: Type_ID,
	min_align, max_align: u64,
}

@(private="package", require_results)
retained_field_tag_set :: proc(artifact: Artifact, symbol: Symbol_ID, text: string, subtype := false) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {return .Invalid_Symbol}
	if data.symbols[int(symbol) - 1].kind != .Variable {return .Invalid_Kind}
	if len(text) == 0 && !subtype {return .None}
	for tag in data.field_tags {
		if tag.symbol == symbol {return .Invalid_Value}
	}
	if u64(len(data.pool)) > u64(max(u32)) ||
	   u64(len(text)) > u64(max(u32)) - u64(len(data.pool)) ||
	   len(data.pool) > max(int) - len(text) || len(data.field_tags) == max(int) {
		return .Too_Large
	}
	if reserve(&data.pool, len(data.pool) + len(text)) != nil ||
	   reserve(&data.field_tags, len(data.field_tags) + 1) != nil {return .Allocation_Failed}
	offset := u32(len(data.pool))
	append(&data.pool, text)
	append(&data.field_tags, Retained_Field_Tag{symbol = symbol, text_off = offset, text_len = u32(len(text)), subtype = subtype})
	return .None
}

@(private="package", require_results)
retained_field_subtype :: proc "contextless" (data: ^Artifact_Data, symbol: Symbol_ID) -> bool {
	for tag in data.field_tags {
		if tag.symbol == symbol {return tag.subtype}
	}
	return false
}

@(private="package", require_results)
retained_field_tag_text :: proc "contextless" (data: ^Artifact_Data, symbol: Symbol_ID) -> string {
	for tag in data.field_tags {
		if tag.symbol == symbol {
			return string(data.pool[int(tag.text_off):int(tag.text_off) + int(tag.text_len)])
		}
	}
	return ""
}

@(private="package", require_results)
retained_field_tag :: proc(artifact: Artifact, symbol: Symbol_ID) -> (string, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return "", error}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {return "", .Invalid_Symbol}
	if data.symbols[int(symbol) - 1].kind != .Variable {return "", .Invalid_Kind}
	return retained_field_tag_text(data, symbol), .None
}

@(private="package", require_results)
retained_field_tag_decode :: proc(input: Retained_Check_Input, id: syntax.Node_ID, report: ^Uncovered_Report) -> ([]u8, int, Error) {
	if id == 0 {return nil, 0, .None}
	return retained_string_node_decode(input, id, .Literal_Expression, report)
}

@(private="package", require_results)
retained_string_node_decode :: proc(input: Retained_Check_Input, id: syntax.Node_ID, kind: syntax.Kind, report: ^Uncovered_Report) -> ([]u8, int, Error) {
	uncovered := input
	uncovered.node = id
	node, error := syntax.node(input.tree, id)
	if error != .None {return nil, 0, .Invalid_Value}
	if node.kind != kind || u64(node.tokens.end) != u64(node.tokens.start) + 1 ||
	   input.text_reader.decode == nil {return nil, 0, retained_uncovered_node(uncovered, report)}
	token, token_error := syntax.token(input.tree, node.tokens.start)
	view, view_error := source.view(input.snapshot)
	if token_error != .None || token.span != node.span || token.span.end < token.span.start {
		return nil, 0, .Invalid_Value
	}
	if view_error != .None || token.span.end > u64(len(view.text)) {return nil, 0, .Invalid_Value}
	#partial switch token.kind {
	case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
	case: return nil, 0, retained_uncovered_node(uncovered, report)
	}
	if token.span.end - token.span.start > u64(max(int)) {return nil, 0, .Too_Large}
	buffer, allocation_error := make([]u8, max(1, int(token.span.end - token.span.start)), input.scratch)
	if allocation_error != nil {return nil, 0, .Allocation_Failed}
	decoded, is_text, decode_error := input.text_reader.decode(input.text_reader.user_data, token, buffer)
	if decode_error != .None {
		delete(buffer, input.scratch)
		return nil, 0, decode_error
	}
	if !is_text || decoded.has_errors || decoded.byte_count < 0 || decoded.byte_count > len(buffer) {
		delete(buffer, input.scratch)
		return nil, 0, retained_uncovered_node(uncovered, report)
	}
	return buffer, decoded.byte_count, .None
}
