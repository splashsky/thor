package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_for :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	op_node, op_node_error := syntax.node(input.tree, operator)
	if op_node_error != .None || op_node.kind != .Operator ||
	   u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {return .Invalid_Value}
	op_token, op_token_error := syntax.token(input.tree, op_node.tokens.start)
	if op_token_error != .None || op_token.kind != .Kw_For {return .Invalid_Value}
	part, part_error := syntax.next_sibling(input.tree, operator)
	if part_error != .None || part == 0 {return .Invalid_Value}
	part_node, part_node_error := syntax.node(input.tree, part)
	if part_node_error != .None {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_note_lexical_scope(input, scope, input.node); proof_error != .None {return proof_error}
	nested := input
	nested.scope, nested.expected_type = scope, 0
	if part_node.kind != .Condition && part_node.kind != .Block_Statement &&
	   part_node.kind != .Do_Body && part_node.kind != .Operator {
		nested.node = part
		if init_error := check_retained_statement(nested, report); init_error != .None {return init_error}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None || part == 0 {return .Invalid_Value}
		part_node, part_node_error = syntax.node(input.tree, part)
		if part_node_error != .None {return .Invalid_Value}
	}
	has_separators := part_node.kind == .Operator
	if has_separators {
		if u64(part_node.tokens.end) != u64(part_node.tokens.start) + 1 {return .Invalid_Value}
		separator, separator_error := syntax.token(input.tree, part_node.tokens.start)
		if separator_error != .None || separator.kind != .Semicolon {return .Invalid_Value}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None || part == 0 {return .Invalid_Value}
		part_node, part_node_error = syntax.node(input.tree, part)
		if part_node_error != .None {return .Invalid_Value}
	}
	expression := syntax.Node_ID(0)
	if part_node.kind == .Condition {
		expression, part_error = syntax.first_child(input.tree, part)
		if part_error != .None || expression == 0 {return .Invalid_Value}
		extra, extra_error := syntax.next_sibling(input.tree, expression)
		if extra_error != .None || extra != 0 {return .Invalid_Value}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None || part == 0 {return .Invalid_Value}
		part_node, part_node_error = syntax.node(input.tree, part)
		if part_node_error != .None {return .Invalid_Value}
	}
	if expression != 0 {
		nested.node = expression
		previous_tree, previous_node := data.program_loop_tree, data.program_loop_node
		if data.program_obligations_enabled {
			inner, _, inner_error := retained_builtin_unparen(input.tree, expression)
			if inner_error != .None {return inner_error}
			data.program_loop_tree, data.program_loop_node = input.tree, inner
		}
		operand, check_error := check_retained_expression(nested, report)
		data.program_loop_tree, data.program_loop_node = previous_tree, previous_node
		if check_error != .None {return check_error}
		if operand.mode != .Invalid {
			if operand.mode == .Type || operand.mode == .No_Value || operand.mode == .Builtin ||
			   operand.mode == .Procedure_Group || operand.mode == .Generic_Record {return retained_uncovered_node(nested, report)}
			class, class_error := retained_value_class(data.artifact, operand.type)
			if class_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
			if class_error != .None {return class_error}
			if class != .Bool {
				if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
				node, node_error := syntax.node(input.tree, expression)
				if node_error != .None {return .Invalid_Value}
				if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM010", severity = .Error, primary = node.span,
					message = "Non-boolean condition in 'for' statement",
				}); record_error != .None {return record_error}
			}
		}
	}
	if has_separators {
		if part_node.kind != .Operator || u64(part_node.tokens.end) != u64(part_node.tokens.start) + 1 {
			return .Invalid_Value
		}
		separator, separator_error := syntax.token(input.tree, part_node.tokens.start)
		if separator_error != .None || separator.kind != .Semicolon {return .Invalid_Value}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None || part == 0 {return .Invalid_Value}
		part_node, part_node_error = syntax.node(input.tree, part)
		if part_node_error != .None {return .Invalid_Value}
		if part_node.kind != .Block_Statement && part_node.kind != .Do_Body {
			if part_node.kind != .Assignment_Statement {
				if obligation_error := retained_program_record_obligation(input.checker, "Loop_Post", part_node.span, part_node.kind); obligation_error != .None {
					return obligation_error
				}
			}
			nested.node = part
			if post_error := check_retained_statement(nested, report); post_error != .None {return post_error}
			part, part_error = syntax.next_sibling(input.tree, part)
			if part_error != .None || part == 0 {return .Invalid_Value}
			part_node, part_node_error = syntax.node(input.tree, part)
			if part_node_error != .None {return .Invalid_Value}
		}
	}
	if part_node.kind != .Block_Statement && part_node.kind != .Do_Body {return retained_uncovered_node(input, report)}
	next, next_error := syntax.next_sibling(input.tree, part)
	if next_error != .None || next != 0 {return retained_uncovered_node(input, report)}
	nested.node = part
	return retained_check_control_body(nested, report)
}
