package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_empty_asm_call :: proc(input: Retained_Check_Input, callee, arguments: syntax.Node_ID) -> (bool, Error) {
	unwrapped, _, unparen_error := retained_builtin_unparen(input.tree, callee)
	if unparen_error != .None {return false, unparen_error}
	template, node_error := syntax.node(input.tree, unwrapped)
	if node_error != .None {return false, .Invalid_Value}
	if template.kind != .Asm_Template || !target.valid_description(input.description) ||
	   (input.description.architecture != "amd64" && input.description.architecture != "arm64") {
		return false, .None
	}
	argument, argument_error := syntax.first_child(input.tree, arguments)
	if argument_error != .None {return false, .Invalid_Value}
	if argument != 0 {return false, .None}
	args, args_error := syntax.node(input.tree, arguments)
	if args_error != .None || args.kind != .Argument_List {return false, .Invalid_Value}
	if u64(args.tokens.end) != u64(args.tokens.start) + 2 {return false, .None}
	operator, operator_error := syntax.first_child(input.tree, unwrapped)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(input.tree, operator)
	if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
	body, body_error := syntax.next_sibling(input.tree, parameters)
	if body_error != .None || body == 0 {return false, .None}
	after, after_error := syntax.next_sibling(input.tree, body)
	op, op_error := syntax.node(input.tree, operator)
	params, params_error := syntax.node(input.tree, parameters)
	region, region_error := syntax.node(input.tree, body)
	if after_error != .None || op_error != .None || params_error != .None || region_error != .None {
		return false, .Invalid_Value
	}
	if after != 0 || op.kind != .Operator || params.kind != .Parameter_List || region.kind != .Asm_Body_Region ||
	   op.tokens.start != template.tokens.start || op.tokens.end != params.tokens.start ||
	   params.tokens.end != region.tokens.start || region.tokens.end != template.tokens.end ||
	   u64(op.tokens.end) != u64(op.tokens.start) + 1 ||
	   u64(params.tokens.end) != u64(params.tokens.start) + 2 ||
	   u64(region.tokens.end) != u64(region.tokens.start) + 2 {
		return false, .None
	}
	param_child, child_error := syntax.first_child(input.tree, parameters)
	body_child, body_child_error := syntax.first_child(input.tree, body)
	if child_error != .None || body_child_error != .None {return false, .Invalid_Value}
	if param_child != 0 || body_child != 0 {return false, .None}
	op_token, e1 := syntax.token(input.tree, op.tokens.start)
	open_params, e2 := syntax.token(input.tree, params.tokens.start)
	close_params, e3 := syntax.token(input.tree, params.tokens.start + 1)
	open_body, e4 := syntax.token(input.tree, region.tokens.start)
	close_body, e5 := syntax.token(input.tree, region.tokens.start + 1)
	open_args, e6 := syntax.token(input.tree, args.tokens.start)
	close_args, e7 := syntax.token(input.tree, args.tokens.start + 1)
	if e1 != .None || e2 != .None || e3 != .None || e4 != .None || e5 != .None ||
	   e6 != .None || e7 != .None {return false, .Invalid_Value}
	if op_token.kind != .Kw_Asm || open_params.kind != .Open_Paren || close_params.kind != .Close_Paren ||
	   open_body.kind != .Open_Brace || close_body.kind != .Close_Brace ||
	   open_args.kind != .Open_Paren || close_args.kind != .Close_Paren ||
	   op_token.synthetic || open_params.synthetic || close_params.synthetic ||
	   open_body.synthetic || close_body.synthetic || open_args.synthetic || close_args.synthetic ||
	   op.span != op_token.span || template.span.start != op_token.span.start ||
	   template.span.end != close_body.span.end || params.span.start != open_params.span.start ||
	   params.span.end != close_params.span.end || region.span.start != open_body.span.start ||
	   region.span.end != close_body.span.end || args.span.start != open_args.span.start ||
	   args.span.end != close_args.span.end {return false, .None}
	return true, .None
}

@(private="package")
retained_expr_asm_argument :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	current := input.node
	parent := node.parent
	for parent != 0 {
		wrapper, wrapper_error := syntax.node(input.tree, parent)
		if wrapper_error != .None {return {}, .Invalid_Value}
		if wrapper.kind != .Parenthesized_Expression {break}
		child, child_error := syntax.first_child(input.tree, parent)
		next, next_error := syntax.next_sibling(input.tree, current)
		if child_error != .None || next_error != .None || child != current || next != 0 {
			return {}, .Invalid_Value
		}
		current, parent = parent, wrapper.parent
	}
	if parent == 0 {return retained_expr_uncovered(input, report)}
	arguments, arguments_error := syntax.node(input.tree, parent)
	if arguments_error != .None {return {}, .Invalid_Value}
	if arguments.kind == .Expression_Statement {
		child, child_error := syntax.first_child(input.tree, parent)
		next, next_error := syntax.next_sibling(input.tree, current)
		if child_error != .None || next_error != .None || child != current || next != 0 {
			return {}, .Invalid_Value
		}
	} else {
		if arguments.kind == .Named_Argument {
			_, value, named_error := retained_named_call_argument(input, parent)
			if named_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
			if named_error != .None {return {}, named_error}
			if value != current || arguments.parent == 0 {return retained_expr_uncovered(input, report)}
			parent = arguments.parent
			arguments, arguments_error = syntax.node(input.tree, parent)
			if arguments_error != .None {return {}, .Invalid_Value}
		}
		if arguments.kind != .Argument_List || arguments.parent == 0 {return retained_expr_uncovered(input, report)}
		call, call_error := syntax.node(input.tree, arguments.parent)
		if call_error != .None {return {}, .Invalid_Value}
		if call.kind != .Call_Expression {return retained_expr_uncovered(input, report)}
		callee, callee_error := syntax.first_child(input.tree, arguments.parent)
		if callee_error != .None || callee == 0 {return {}, .Invalid_Value}
		list, list_error := syntax.next_sibling(input.tree, callee)
		if list_error != .None {return {}, .Invalid_Value}
		if list != parent {return retained_expr_uncovered(input, report)}
	}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.kind != .Kw_Asm || token.span != operator_node.span {
		return {}, .Invalid_Value
	}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	message := "Illegal use of a asm group"
	mode := Addressing_Mode.Invalid
	if node.kind == .Asm_Template {
		message = "'asm' templates must either be defined as a declaration or within a procedure call directly"
		mode = .No_Value
	}
	finding := diagnostic.Message{code = "SEM160", severity = .Error, primary = node.span, message = message}
	if diagnostic_error := retained_record_diagnostic(input.diagnostics, finding); diagnostic_error != .None {
		return {}, diagnostic_error
	}
	return {mode = mode, provenance = {input.node, node.span}}, .None
}
