package semantic

import "../syntax"

@(private="package")
Retained_Expression_Handler :: #type proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error)

@(private="package", require_results)
retained_expression_handler :: proc "contextless" (kind: syntax.Kind) -> Retained_Expression_Handler {
	#partial switch kind {
	case .Identifier_Expression: return retained_expr_identifier
	case .Literal_Expression: return retained_expr_literal
	case .Unary_Expression: return retained_expr_unary
	case .Binary_Expression: return retained_expr_binary
	case .Parenthesized_Expression: return retained_expr_parenthesized
	case .Conditional_Expression: return retained_expr_conditional
	case .Implicit_Selector_Expression: return retained_expr_implicit_selector
	case .Or_Else_Expression: return retained_expr_or_else
	case .Range_Expression: return retained_expr_range
	case .Selector_Expression: return retained_expr_selector
	case .Call_Expression: return retained_expr_call
	case .Index_Expression: return retained_expr_index
	case .Slice_Expression: return retained_expr_slice
	case .Matrix_Index_Expression: return retained_expr_matrix_index
	case .Dereference_Expression: return retained_expr_dereference
	case .Or_Return_Expression: return retained_expr_or_return
	case .Or_Branch_Expression: return retained_expr_or_branch
	case .Type_Assertion_Expression: return retained_expr_type_assertion
	case .Cast_Expression: return retained_expr_cast
	case .Composite_Expression: return retained_expr_composite
	case .Procedure_Expression: return retained_expr_procedure
	case .Procedure_Group: return retained_expr_procedure_group
	case .Asm_Template, .Asm_Group: return retained_expr_asm_argument
	case .Basic_Directive: return retained_expr_basic_directive
	case .Checking_Expression: return retained_expr_checking
	case .Partial_Expression: return retained_expr_partial
	case .Call_Policy_Expression: return retained_expr_call_policy
	case .Polymorphic_Type: return retained_expr_polymorphic
	case .Helper_Type, .Distinct_Type: return retained_expr_type
	}
	if retained_type_constructor(kind) {return retained_expr_type}
	return nil
}

@(require_results)
retained_is_expression :: proc "contextless" (kind: syntax.Kind) -> bool {
	return retained_expression_handler(kind) != nil
}

@(require_results)
check_retained_expression :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	handler := retained_expression_handler(node.kind)
	if handler == nil {return {}, retained_uncovered_node(input, report)}
	return handler(input, report)
}

@(private="package", require_results)
retained_expr_uncovered :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, origin := #caller_location) -> (Retained_Operand, Error) {
	return {}, retained_uncovered_node(input, report, origin)
}
