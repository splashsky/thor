package semantic

import "../syntax"

@(private="package")
Retained_Control_Flow_Statement :: struct {
	node: syntax.Node_ID,
	terminates: bool,
}

@(private="package")
Retained_Control_Flow_Selection :: struct {
	node, selected: syntax.Node_ID,
}

@(private="package")
Retained_Control_Flow_Data :: struct {
	break_targets: [dynamic]syntax.Node_ID,
	statements: [dynamic]Retained_Control_Flow_Statement,
	selections: [dynamic]Retained_Control_Flow_Selection,
	complete: bool,
}

@(private="package")
Retained_Branch_Resolution :: struct {
	procedure_found, in_defer, uncovered_context: bool,
	target, termination_target: syntax.Node_ID,
}

@(private="package", require_results)
retained_resolve_branch_target :: proc(input: Retained_Check_Input, branch, continuation, direct_defer_blocks: bool) -> (Retained_Branch_Resolution, Error) {
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return {}, .Invalid_Value}
	result: Retained_Branch_Resolution
	path := input.node
	case_body, targets_closed, termination_closed := false, false, false
	for parent := node.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		path_node, path_error := syntax.node(input.tree, path)
		if ancestor_error != .None || path_error != .None {return {}, .Invalid_Value}
		if ancestor.kind == .Defer_Statement {
			result.in_defer = true
			if direct_defer_blocks || path_node.kind == .Block_Statement {targets_closed = true}
		}
		if ancestor.kind == .Procedure_Expression {result.procedure_found = true; break}
		if branch {
			if ancestor.kind == .Case_Body {case_body = true}
			if ancestor.kind == .Unroll_For_Statement &&
			   (path_node.kind == .Block_Statement || path_node.kind == .Do_Body) {
				targets_closed, termination_closed = true, true
			}
			if (ancestor.kind == .For_Statement || ancestor.kind == .Range_For_Statement) &&
			   (path_node.kind == .Block_Statement || path_node.kind == .Do_Body) {
				if result.termination_target == 0 && !termination_closed {result.termination_target = parent}
				if result.target == 0 && !targets_closed {result.target = parent}
			}
			if ancestor.kind == .Switch_Statement || ancestor.kind == .Type_Switch_Statement {
				if path_node.kind == .Switch_Body && case_body && !continuation {
					if result.termination_target == 0 && !termination_closed {result.termination_target = parent}
					if result.target == 0 && !targets_closed {result.target = parent}
				}
				case_body = false
			}
		}
		path = parent
		parent = ancestor.parent
	}
	return result, .None
}

@(private="package", require_results)
retained_flow_break :: proc(input: Retained_Check_Input, target: syntax.Node_ID) -> Error {
	if input.control_flow == nil {return .None}
	if target == 0 {return .Invalid_Value}
	flow := (^Retained_Control_Flow_Data)(input.control_flow)
	if flow.complete {return .Invalid_Value}
	if len(flow.break_targets) == max(int) {return .Too_Large}
	if reserve(&flow.break_targets, len(flow.break_targets) + 1) != nil {return .Allocation_Failed}
	append(&flow.break_targets, target)
	return .None
}

@(private="package", require_results)
retained_optional_break_flow :: proc(input: Retained_Check_Input, target: syntax.Node_ID) -> Error {
	if target != 0 {
		if flow_error := retained_flow_break(input, target); flow_error != .None {return flow_error}
	}
	if input.control_flow == nil {return .None}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return .Invalid_Value}
	path := input.node
	for parent := node.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		path_node, path_error := syntax.node(input.tree, path)
		if ancestor_error != .None || path_error != .None {return .Invalid_Value}
		if ancestor.kind == .Procedure_Expression {break}
		if ancestor.kind == .Unroll_For_Statement &&
		   (path_node.kind == .Block_Statement || path_node.kind == .Do_Body) {break}
		if parent != target && ancestor.parent != 0 &&
		   (ancestor.kind == .For_Statement || ancestor.kind == .Range_For_Statement) {
			owner, owner_error := syntax.node(input.tree, ancestor.parent)
			if owner_error != .None {return .Invalid_Value}
			if owner.kind == .Labeled_Statement {
				if flow_error := retained_flow_break(input, parent); flow_error != .None {return flow_error}
			}
		}
		path, parent = parent, ancestor.parent
	}
	return .None
}

@(private="package", require_results)
retained_flow_statement :: proc(input: Retained_Check_Input, terminates: bool) -> Error {
	if input.control_flow == nil {return .None}
	flow := (^Retained_Control_Flow_Data)(input.control_flow)
	if flow.complete || input.node == 0 {return .Invalid_Value}
	if len(flow.statements) == max(int) {return .Too_Large}
	if reserve(&flow.statements, len(flow.statements) + 1) != nil {return .Allocation_Failed}
	append(&flow.statements, Retained_Control_Flow_Statement{input.node, terminates})
	return .None
}
