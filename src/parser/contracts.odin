package parser

import "../syntax"
import "../source"
import "../lexer"

Unit :: struct {
	root: syntax.Node_ID,
}

Input_Token :: struct {
	kind: lexer.Kind,
	span: source.Span,
	origin: lexer.Token_Index,
	synthetic: bool,
}

Input_Result :: struct {
	token_count: int,
	diagnostic_count: int,
	has_errors: bool,
}

Input_Error :: enum {
	None,
	Invalid_Source,
	Invalid_Stream,
	Insufficient_Buffers,
	Too_Large,
}
