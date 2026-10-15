package syntax

import "../source"
import "../lexer"

Node_ID :: distinct u32

Node_Ref :: struct {
	id: Node_ID,
	span: source.Span,
}

Tree :: distinct rawptr
Token_Index :: distinct u32

Token_Range :: struct {
	start, end: Token_Index,
}

Token :: struct {
	kind: lexer.Kind,
	span: source.Span,
	origin: lexer.Token_Index,
	synthetic: bool,
}

Kind :: enum {
	File,
	File_Tag,
	Package_Clause,
	Import_Declaration,
	Value_Declaration,
	Name,
	Type_Region,
	Value_Region,
	Region,
	Operator,
	Identifier_Expression,
	Literal_Expression,
	Unary_Expression,
	Binary_Expression,
	Parenthesized_Expression,
	Conditional_Expression,
	Implicit_Selector_Expression,
	Or_Else_Expression,
	Range_Expression,
	Selector_Expression,
	Call_Expression,
	Argument_List,
	Named_Argument,
	Spread_Argument,
	Subscript,
	Index_Expression,
	Slice_Expression,
	Matrix_Index_Expression,
	Dereference_Expression,
	Or_Return_Expression,
	Or_Branch_Expression,
	Type_Assertion_Expression,
	Pointer_Type,
	Multi_Pointer_Type,
	Slice_Type,
	Array_Type,
	Dynamic_Array_Type,
	Fixed_Dynamic_Array_Type,
	Map_Type,
	Distinct_Type,
	Type_Parameters,
	Type_Argument,
	Cast_Expression,
	Composite_Expression,
	Element_List,
	Element_Value,
	Struct_Type,
	Union_Type,
	Enum_Type,
	Field_List,
	Field_Declaration,
	Name_List,
	Enum_Field,
	Procedure_Type,
	Procedure_Expression,
	Calling_Convention,
	Parameter_List,
	Result_List,
	Parameter_Declaration,
	Variadic_Type,
	Body_Region,
	Block_Statement,
	Empty_Statement,
	Expression_Statement,
	Expression_List,
	Assignment_Statement,
	Local_Declaration,
	Return_Statement,
	Branch_Statement,
	Defer_Statement,
	Using_Statement,
	If_Statement,
	When_Statement,
	Condition,
	Do_Body,
	For_Statement,
	Range_For_Statement,
	Iteration_Clause,
	Switch_Statement,
	Type_Switch_Statement,
	Switch_Value,
	Type_Switch_Clause,
	Switch_Body,
	Case_Clause,
	Case_Body,
	Label_Declaration,
	Labeled_Statement,
	Invalid,
}

Node :: struct {
	kind: Kind,
	parent: Node_ID,
	span: source.Span,
	tokens: Token_Range,
}

Error :: enum {
	None,
	Invalid_Source,
	Invalid_Tokens,
	Invalid_Nodes,
	Invalid_Allocator,
	Allocation_Failed,
	Too_Large,
	Invalid_Tree,
	Invalid_Node,
	Invalid_Token,
}
