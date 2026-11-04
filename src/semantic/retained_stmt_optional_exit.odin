package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_stmt_optional_exit :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Or_Return_Expression && node.kind != .Or_Branch_Expression ||
	   input.enclosing_procedure == 0 {return retained_expr_uncovered(input, report)}
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None || child == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node = child
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	return retained_check_optional_exit(input, report, value)
}

@(private="package", require_results)
retained_check_optional_exit :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, value: Retained_Operand) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Or_Return_Expression && node.kind != .Or_Branch_Expression ||
	   input.enclosing_procedure == 0 {
		return retained_expr_uncovered(input, report)
	}
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None || child == 0 {return {}, .Invalid_Value}
	if value.provenance.id != child {return {}, .Invalid_Value}
	operator, operator_error := syntax.next_sibling(input.tree, child)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	next, next_error := syntax.next_sibling(input.tree, operator)
	if operator_node_error != .None || next_error != .None ||
	   operator_node.kind != .Operator || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
		return {}, .Invalid_Value
	}
	if next != 0 {
		if node.kind == .Or_Branch_Expression {return retained_expr_uncovered(input, report)}
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || token.span != operator_node.span {
		return {}, .Invalid_Value
	}
	if node.kind == .Or_Return_Expression && token.kind != .Kw_Or_Return ||
	   node.kind == .Or_Branch_Expression && token.kind != .Kw_Or_Break && token.kind != .Kw_Or_Continue {
		return {}, .Invalid_Value
	}
	found_procedure, target_found, case_body, in_defer, targets_closed := false, false, false, false, false
	branch_target := syntax.Node_ID(0)
	path := input.node
	for parent := node.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		path_node, path_error := syntax.node(input.tree, path)
		if ancestor_error != .None || path_error != .None {return {}, .Invalid_Value}
		if ancestor.kind == .Defer_Statement {
			in_defer = true
			if path_node.kind == .Block_Statement {targets_closed = true}
		}
		if ancestor.kind == .Procedure_Expression {found_procedure = true; break}
		if node.kind == .Or_Branch_Expression {
			if ancestor.kind == .Case_Body {case_body = true}
			if ancestor.kind == .Unroll_For_Statement || ancestor.kind == .Type_Switch_Statement {
				return retained_expr_uncovered(input, report)
			}
			if !target_found && !targets_closed && (ancestor.kind == .For_Statement || ancestor.kind == .Range_For_Statement) &&
			   path_node.kind == .Block_Statement {
				target_found = true
				branch_target = parent
			}
			if ancestor.kind == .Switch_Statement {
				if !target_found && !targets_closed && path_node.kind == .Switch_Body && case_body && token.kind == .Kw_Or_Break {
					target_found = true
					branch_target = parent
				}
				case_body = false
			}
		}
		path = parent
		parent = ancestor.parent
	}
	if !found_procedure {return retained_expr_uncovered(input, report)}
	success, failure, split_error := retained_optional_split(input.checker, input.tree, value)
	if split_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
	if split_error != .None {return {}, split_error}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, failure)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if class != .Bool {return retained_expr_uncovered(input, report)}
	result := Retained_Operand{mode = .No_Value, provenance = {input.node, node.span}}
	if success != 0 {result.mode, result.type = .Value, success}
	if node.kind == .Or_Branch_Expression {
		if target_found && token.kind == .Kw_Or_Break {
			if flow_error := retained_flow_break(input, branch_target); flow_error != .None {return {}, flow_error}
		}
		if in_defer {
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			message := "'or_break' cannot be used within a 'defer'"
			if token.kind == .Kw_Or_Continue {message = "'or_continue' cannot be used within a 'defer'"}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span, message = message,
			}); diagnostic_error != .None {return {}, diagnostic_error}
		}
		if target_found {return result, .None}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		message := "'or_break' only allowed in non-inline loops or 'switch' statements"
		if token.kind == .Kw_Or_Continue {message = "'or_continue' only allowed in non-inline loops"}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = {token.span.file, token.span.start, token.span.start},
			message = message,
		}); diagnostic_error != .None {return {}, diagnostic_error}
		return result, .None
	}
	count, count_error := proc_result_count(data.artifact, input.enclosing_procedure)
	if count_error != .None {return {}, count_error}
	if count != 0 {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, artifact_error}
		signature := artifact.types[int(input.enclosing_procedure) - 1]
		last := Type_ID(0)
		named := false
		for result in artifact.symbols {
			if result.scope != signature.results {continue}
			if last == 0 {named = result.name_len != 0}
			last = result.type
		}
		if last == 0 {return retained_expr_uncovered(input, report)}
		last_class, last_error := retained_value_class(data.artifact, last)
		if last_error != .None && last_error != .Invalid_Kind {return {}, last_error}
		if last_error == .Invalid_Kind || last_class != .Bool {
			assignable, assign_error := retained_is_assignable_to(input, {mode = .Value, type = failure}, last, false)
			if assign_error == .Invalid_Kind || assign_error == .Uncovered_Construct {
				return retained_expr_uncovered(input, report)
			}
			if assign_error != .None {return {}, assign_error}
			if !assignable {return retained_expr_uncovered(input, report)}
		}
		if count > 1 && !named {
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span,
				message = "'or_return' within a procedure with more than 1 return value requires that the return values are named, allowing for early return",
			}); diagnostic_error != .None {return {}, diagnostic_error}
			return result, .None
		}
		if in_defer {
			if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
			if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = node.span,
				message = "'or_return' cannot be used within a defer statement",
			}); diagnostic_error != .None {return {}, diagnostic_error}
		}
		return result, .None
	}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span,
		message = "'or_return' requires the current procedure to have at least one return value",
	}); diagnostic_error != .None {return {}, diagnostic_error}
	return result, .None
}
