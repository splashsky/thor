package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_stmt_branch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	node, node_error := syntax.node(input.tree, operator)
	if node_error != .None || node.kind != .Operator || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
		return .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, node.tokens.start)
	if token_error != .None || token.span != node.span {return .Invalid_Value}
	if token.kind == .Kw_Fallthrough {
		extra, extra_error := syntax.next_sibling(input.tree, operator)
		if extra_error != .None {return .Invalid_Value}
		if extra != 0 {return retained_uncovered_node(input, report)}
		return retained_stmt_fallthrough(input, report, token)
	}
	if token.kind != .Kw_Break && token.kind != .Kw_Continue {return retained_uncovered_node(input, report)}
	label, label_error := syntax.next_sibling(input.tree, operator)
	if label_error != .None {return .Invalid_Value}
	if label != 0 {return retained_stmt_labeled_branch(input, label, token.kind == .Kw_Continue, report)}
	resolution, resolution_error := retained_resolve_branch_target(input, true, token.kind == .Kw_Continue, true)
	if resolution_error != .None {return resolution_error}
	if !resolution.procedure_found || resolution.uncovered_context {return retained_uncovered_node(input, report)}
	if token.kind == .Kw_Break && resolution.termination_target != 0 {
		if flow_error := retained_flow_break(input, resolution.termination_target); flow_error != .None {return flow_error}
	}

	if resolution.target != 0 {return .None}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	message := "'break' only allowed in non-inline loops or 'switch' statements"
	if token.kind == .Kw_Continue {message = "'continue' only allowed in non-inline loops"}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error,
		primary = {token.span.file, token.span.start, token.span.start}, message = message,
	})
}

@(private="package")
retained_stmt_fallthrough :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, token: syntax.Token) -> Error {
	if input.enclosing_procedure == 0 {return retained_uncovered_node(input, report)}
	current := input.node
	illegal := false
	in_defer := false
	for {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None || node.parent == 0 {return retained_uncovered_node(input, report)}
		parent, parent_error := syntax.node(input.tree, node.parent)
		if parent_error != .None {return .Invalid_Value}
		boundary := false
		#partial switch parent.kind {
		case .Block_Statement, .Case_Body:
			for next, next_error := syntax.next_sibling(input.tree, current); next != 0; {
				if next_error != .None {return .Invalid_Value}
				sibling, sibling_error := syntax.node(input.tree, next)
				if sibling_error != .None {return .Invalid_Value}
				if sibling.kind != .Empty_Statement {illegal = true}
				next, next_error = syntax.next_sibling(input.tree, next)
			}
			if parent.kind == .Case_Body {
				clause, clause_error := syntax.node(input.tree, parent.parent)
				if clause_error != .None || clause.kind != .Case_Clause {return .Invalid_Value}
				body, body_error := syntax.node(input.tree, clause.parent)
				if body_error != .None || body.kind != .Switch_Body {return .Invalid_Value}
				switch_node, switch_error := syntax.node(input.tree, body.parent)
				if switch_error != .None {return .Invalid_Value}
				if switch_node.kind == .Type_Switch_Statement {
					if !in_defer {
						if input.diagnostics == nil {return retained_uncovered_node(input, report)}
						return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
							code = "SEM010", severity = .Error, primary = {token.span.file, token.span.start, token.span.start},
							message = "'fallthrough' statement not allowed within a type switch statement",
						})
					}
					illegal = true
				} else if switch_node.kind != .Switch_Statement {
					return retained_uncovered_node(input, report)
				}
				if !illegal {
					if input.lexical_body == nil || input.control_flow == nil {
						return retained_uncovered_node(input, report)
					}
					return .None
				}
				boundary = true
			}
		case .For_Statement, .Range_For_Statement, .Unroll_For_Statement, .If_Statement, .Do_Body:
			illegal = true
		case .Defer_Statement:
			illegal, in_defer = true, true
		case .Region:
			owner, owner_error := syntax.node(input.tree, parent.parent)
			if owner_error != .None || owner.kind != .Procedure_Expression || node.kind != .Block_Statement {
				return retained_uncovered_node(input, report)
			}
		case .Procedure_Expression:
			illegal = true
			boundary = true
		case:
			return retained_uncovered_node(input, report)
		}
		if boundary {break}
		current = node.parent
	}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = {token.span.file, token.span.start, token.span.start},
		message = "'fallthrough' statement in illegal position, expected at the end of a 'case' block",
	})
}

@(private="package")
retained_stmt_labeled_branch :: proc(input: Retained_Check_Input, label: syntax.Node_ID, continuation: bool, report: ^Uncovered_Report, optional := false) -> Error {
	if input.lexical_body == nil || input.control_flow == nil {return retained_uncovered_node(input, report)}
	label_node, label_error := syntax.node(input.tree, label)
	next, next_error := syntax.next_sibling(input.tree, label)
	view, view_error := source.view(input.snapshot)
	if label_error != .None || next_error != .None || next != 0 || view_error != .None ||
	   label_node.span.end < label_node.span.start ||
	   label_node.span.end > u64(len(view.text)) {return .Invalid_Value}
	if label_node.kind != .Name {
		if optional {return retained_uncovered_node(input, report)}
		return .Invalid_Value
	}
	name := view.text[int(label_node.span.start):int(label_node.span.end)]
	if name == "" {return retained_uncovered_node(input, report)}
	if optional {
		resolution, resolution_error := retained_resolve_branch_target(input, true, continuation, false)
		if resolution_error != .None {return resolution_error}
		if !resolution.procedure_found || resolution.uncovered_context {return retained_uncovered_node(input, report)}
		if resolution.in_defer {
			if input.diagnostics == nil {return retained_uncovered_node(input, report)}
			message := "A labelled 'or_break' cannot be used within a 'defer'"
			if continuation {message = "A labelled 'or_continue' cannot be used within a 'defer'"}
			return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM021", severity = .Error, primary = label_node.span, message = message,
			})
		}
	}
	if name == "_" {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM025", severity = .Error, primary = label_node.span,
			message = "'_' cannot be used as a value",
		})
	}
	resolution, resolution_error := retained_resolve_branch_target(input, true, continuation, true)
	if resolution_error != .None {return resolution_error}
	if !resolution.procedure_found || resolution.uncovered_context {
		return retained_uncovered_node(input, report)
	}
	symbol, lookup_error := retained_lookup_checked(input, name, report)
	if lookup_error == .Unresolved {
		return retained_undeclared_name(input, report, label_node.span, name)
	}
	if lookup_error != .None {return lookup_error}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	target := syntax.Node_ID(0)
	for entry in body.labels {
		if entry.symbol == symbol {target = entry.target; break}
	}
	if target == 0 {
		data := (^Retained_Checker_Data)(input.checker)
		kind, kind_error := symbol_kind(data.artifact, symbol)
		if kind_error != .None {return kind_error}
		if kind == .Label {return retained_uncovered_node(input, report)}
		return retained_labeled_branch_error(input, report, label_node.span, "'", name, "' is not a label")
	}
	target_node, target_error := syntax.node(input.tree, target)
	if target_error != .None {return .Invalid_Value}
	branch, branch_error := syntax.node(input.tree, input.node)
	if branch_error != .None {return .Invalid_Value}
	found := false
	for parent := branch.parent; parent != 0; {
		if parent == target {found = true; break}
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return .Invalid_Value}
		if ancestor.kind == .Procedure_Expression {break}
		parent = ancestor.parent
	}
	if !found {return retained_uncovered_node(input, report)}
	if continuation && target_node.kind != .For_Statement && target_node.kind != .Range_For_Statement {
		suffix := "' can only be used with 'break'"
		if optional {suffix = "' can only be used with 'or_break'"}
		return retained_labeled_branch_error(input, report, label_node.span, "Label '", name, suffix)
	}
	for parent := branch.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return .Invalid_Value}
		if parent == target {
			if !continuation {
				if flow_error := retained_flow_break(input, parent); flow_error != .None {return flow_error}
			}
			break
		}
		if ancestor.kind == .For_Statement || ancestor.kind == .Range_For_Statement ||
		   ancestor.kind == .Switch_Statement || ancestor.kind == .Type_Switch_Statement {
			if flow_error := retained_flow_break(input, parent); flow_error != .None {return flow_error}
		}
		parent = ancestor.parent
	}
	if resolution.in_defer {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		message := "A labelled 'break' cannot be used within a 'defer'"
		if continuation {message = "A labelled 'continue' cannot be used within a 'defer'"}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM021", severity = .Error, primary = label_node.span, message = message,
		})
	}
	return .None
}

@(private="package", require_results)
retained_labeled_branch_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, prefix, name, suffix: string) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], suffix)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM021", severity = .Error, primary = span, message = string(message[:at]),
	})
}
