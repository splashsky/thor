package semantic

import "../syntax"

@(private="package")
Retained_Control_Flow_Statement :: struct {
	node: syntax.Node_ID,
	terminates: bool,
}

@(private="package")
Retained_Control_Flow_Data :: struct {
	break_targets: [dynamic]syntax.Node_ID,
	statements: [dynamic]Retained_Control_Flow_Statement,
	complete: bool,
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
retained_flow_statement :: proc(input: Retained_Check_Input, terminates: bool) -> Error {
	if input.control_flow == nil {return .None}
	flow := (^Retained_Control_Flow_Data)(input.control_flow)
	if flow.complete || input.node == 0 {return .Invalid_Value}
	if len(flow.statements) == max(int) {return .Too_Large}
	if reserve(&flow.statements, len(flow.statements) + 1) != nil {return .Allocation_Failed}
	append(&flow.statements, Retained_Control_Flow_Statement{input.node, terminates})
	return .None
}
