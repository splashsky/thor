package parser

import "../syntax"

Input_Token :: syntax.Token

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

Outline_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	has_errors: bool,
}

Outline_Error :: enum {
	None,
	Invalid_Source,
	Invalid_Stream,
	Insufficient_Workspace,
	Insufficient_Buffers,
	Too_Large,
}
