package semantic

import "../source"

Type_ID :: distinct u32
Symbol_ID :: distinct u32

Expression :: struct {
	type: Type_ID,
	span: source.Span,
}
