package semantic

import "../syntax"

@(private="package")
Retained_Statement_Handler :: #type proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error

@(private="package", require_results)
retained_statement_handler :: proc "contextless" (kind: syntax.Kind) -> Retained_Statement_Handler {
	#partial switch kind {
	case .Block_Statement: return retained_stmt_block
	case .Empty_Statement: return retained_stmt_empty
	case .Expression_Statement: return retained_stmt_expression
	case .Assignment_Statement: return retained_stmt_assignment
	case .Local_Declaration: return retained_stmt_declaration
	case .Attributed_Declaration: return retained_stmt_attributed
	case .Return_Statement: return retained_stmt_return
	case .Branch_Statement: return retained_stmt_branch
	case .Defer_Statement: return retained_stmt_defer
	case .Using_Statement: return retained_stmt_using
	case .If_Statement: return retained_stmt_if
	case .When_Statement: return retained_stmt_when
	case .For_Statement: return retained_stmt_for
	case .Range_For_Statement: return retained_stmt_range_for
	case .Switch_Statement: return retained_stmt_switch
	case .Type_Switch_Statement: return retained_stmt_type_switch
	case .Label_Declaration: return retained_stmt_label
	case .Labeled_Statement: return retained_stmt_labeled
	case .Checking_Statement: return retained_stmt_checking
	case .Control_Directive_Statement: return retained_stmt_control_directive
	case .Unroll_For_Statement: return retained_stmt_unroll_for
	case .Call_Policy_Statement: return retained_stmt_call_policy
	}
	return nil
}

@(require_results)
retained_is_statement :: proc "contextless" (kind: syntax.Kind) -> bool {
	return retained_statement_handler(kind) != nil
}

@(require_results)
check_retained_statement :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	node, error := retained_check_node(input, report)
	if error != .None {return error}
	handler := retained_statement_handler(node.kind)
	if handler == nil {return retained_uncovered_node(input, report)}
	return handler(input, report)
}
