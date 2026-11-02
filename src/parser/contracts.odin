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

Expression_Workspace :: distinct rawptr

Expression_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	region_count: int,
	expression: syntax.Node_ID,
	has_errors: bool,
}

File_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	region_count: int,
	has_errors: bool,
	complete: bool,
}

Type_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	region_count: int,
	type_node: syntax.Node_ID,
	has_errors: bool,
}

Body_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	region_count: int,
	body: syntax.Node_ID,
	has_errors: bool,
}

Foreign_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	region_count: int,
	declaration: syntax.Node_ID,
	has_errors: bool,
}

Foreign_Body_Scope :: enum {File, Procedure}

Foreign_Body_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	region_count: int,
	body: syntax.Node_ID,
	scope: Foreign_Body_Scope,
	has_errors: bool,
}

Attribute_Group_Result :: struct {
	node_count: int,
	diagnostic_count: int,
	region_count: int,
	group: syntax.Node_ID,
	has_errors: bool,
}

Expression_Error :: enum {
	None,
	Invalid_Source,
	Invalid_Stream,
	Invalid_Range,
	Invalid_Capacity,
	Invalid_Allocator,
	Allocation_Failed,
	Invalid_Workspace,
	Insufficient_Workspace,
	Insufficient_Buffers,
	Too_Large,
	Invalid_Context,
}
