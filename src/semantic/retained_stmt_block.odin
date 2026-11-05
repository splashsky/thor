package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_block_local_options_known :: proc(input: Retained_Check_Input) -> (bool, Error) {
	if input.options.vet != {} || input.options.strict_style {return false, .None}
	_, supported, policy_error := retained_body_using_policy(input)
	if policy_error != .None || !supported {return false, policy_error}
	return true, .None
}

@(private="package", require_results)
retained_body_using_policy :: proc(input: Retained_Check_Input, no_instrumentation: ^bool = nil) -> (enabled, supported: bool, error: Error) {
	if no_instrumentation != nil {no_instrumentation^ = false}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, false, .Invalid_Value}
	child, child_error := syntax.first_child(input.tree, 1)
	if child_error != .None {return false, false, .Invalid_Value}
	enabled = false
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return false, false, .Invalid_Value}
		if node.kind == .File_Tag {
			if node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
				return false, false, .Invalid_Value
			}
			tag := view.text[int(node.span.start):int(node.span.end)]
			if len(tag) < 2 || tag[:2] != "#+" {return false, false, .Invalid_Value}
			tag = retained_tag_trim(tag[2:])
			if tag == "no-instrumentation" {
				if no_instrumentation != nil {no_instrumentation^ = true}
				child, child_error = syntax.next_sibling(input.tree, child)
				if child_error != .None {return false, false, .Invalid_Value}
				continue
			}
			if tag == "private" || tag == "private package" || tag == "private file" ||
			   len(tag) > len("build") && tag[:len("build")] == "build" &&
			   tag[len("build")] == ' ' {
				child, child_error = syntax.next_sibling(input.tree, child)
				if child_error != .None {return false, false, .Invalid_Value}
				continue
			}
			if input.options.vet == {} && retained_body_vet_disables_only(tag) {
				child, child_error = syntax.next_sibling(input.tree, child)
				if child_error != .None {return false, false, .Invalid_Value}
				continue
			}
			if tag == "feature" {
				child, child_error = syntax.next_sibling(input.tree, child)
				if child_error != .None {return false, false, .Invalid_Value}
				continue
			}
			if len(tag) <= len("feature ") || tag[:len("feature ")] != "feature " {
				return false, false, .None
			}
			tag = retained_tag_trim(tag[len("feature "):])
			positive, negative := false, false
			for tag != "" {
				end := 0
				for end < len(tag) && tag[end] != ' ' && tag[end] != '\t' &&
				    tag[end] != '\r' && tag[end] != '\n' && tag[end] != '\v' && tag[end] != '\f' {
					end += 1
				}
				switch tag[:end] {
				case "using-stmt": positive = true
				case "!using-stmt": negative = true
				case: return false, false, .None
				}
				tag = retained_tag_trim(tag[end:])
			}
			enabled = enabled || positive && !negative
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, false, .Invalid_Value}
	}
	return enabled, true, .None
}

@(private="package", require_results)
retained_body_vet_disables_only :: proc(tag: string) -> bool {
	if len(tag) <= len("vet ") || tag[:len("vet ")] != "vet " {return false}
	rest := retained_tag_trim(tag[len("vet "):])
	if rest == "" {return false}
	for rest != "" {
		end := 0
		for end < len(rest) && rest[end] != ' ' && rest[end] != '\t' &&
		    rest[end] != '\r' && rest[end] != '\n' && rest[end] != '\v' && rest[end] != '\f' {
			end += 1
		}
		word := rest[:end]
		switch word {
		case "!unused", "!unused-variables", "!unused-imports", "!unused-procedures",
		     "!shadowing", "!using-stmt", "!using-param", "!style", "!semicolon",
		     "!deprecated", "!cast", "!tabs", "!explicit-allocators", "!when-shadowing":
		case:
			return false
		}
		rest = retained_tag_trim(rest[end:])
	}
	return true
}

@(private="package")
retained_stmt_block :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_prepare_lexical_scope(input, scope, input.node, report); proof_error != .None {return proof_error}
	nested := input
	nested.scope = scope
	nested.expected_type = 0
	nonempty_count := 0
	for current := child; current != 0; {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		constant, constant_error := retained_body_constant_statement(nested, current)
		if constant_error != .None {return constant_error}
		if node.kind != .Empty_Statement && !constant {nonempty_count += 1}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	return retained_check_statement_sequence(nested, report, child, nonempty_count)
}

@(private="package", require_results)
retained_do_body_statement :: proc(tree: syntax.Tree, body: syntax.Node_ID) -> (syntax.Node_ID, Error) {
	operator, operator_error := syntax.first_child(tree, body)
	if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
	node, node_error := syntax.node(tree, operator)
	if node_error != .None || node.kind != .Operator || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
		return 0, .Invalid_Value
	}
	token, token_error := syntax.token(tree, node.tokens.start)
	if token_error != .None || token.kind != .Kw_Do || token.span != node.span {return 0, .Invalid_Value}
	statement, statement_error := syntax.next_sibling(tree, operator)
	if statement_error != .None || statement == 0 {return 0, .Invalid_Value}
	next, next_error := syntax.next_sibling(tree, statement)
	if next_error != .None || next != 0 {return 0, .Invalid_Value}
	return statement, .None
}

@(private="package", require_results)
retained_check_control_body :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return .Invalid_Value}
	if node.kind == .Block_Statement || node.kind == .Do_Body {
		if error := retained_control_body_single_declaration(input, report, node.kind == .Do_Body); error != .None {return error}
	}
	if node.kind != .Do_Body {return check_retained_statement(input, report)}
	statement, statement_error := retained_do_body_statement(input.tree, input.node)
	if statement_error != .None {return statement_error}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_note_lexical_scope(input, scope, input.node); proof_error != .None {return proof_error}
	nested := input
	nested.scope, nested.node = scope, statement
	return check_retained_statement(nested, report)
}

@(private="package", require_results)
retained_control_body_single_declaration :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, do_body: bool) -> Error {
	statement := syntax.Node_ID(0)
	if do_body {
		error: Error
		statement, error = retained_do_body_statement(input.tree, input.node)
		if error != .None {return error}
	} else {
		child, error := syntax.first_child(input.tree, input.node)
		if error != .None {return .Invalid_Value}
		for child != 0 {
			node, node_error := syntax.node(input.tree, child)
			if node_error != .None {return .Invalid_Value}
			if node.kind != .Empty_Statement {
				if statement != 0 {return .None}
				statement = child
			}
			child, error = syntax.next_sibling(input.tree, child)
			if error != .None {return .Invalid_Value}
		}
	}
	if statement == 0 {return .None}
	node, node_error := syntax.node(input.tree, statement)
	if node_error != .None {return .Invalid_Value}
	if node.kind != .Local_Declaration {return .None}
	names, names_error := syntax.first_child(input.tree, statement)
	if names_error != .None || names == 0 {return .Invalid_Value}
	names_node, names_node_error := syntax.node(input.tree, names)
	if names_node_error != .None || names_node.kind != .Name_List {return .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None {return .Invalid_Value}
	for name != 0 {
		part, part_error := syntax.node(input.tree, name)
		if part_error != .None || part.kind != .Name || part.span.end < part.span.start ||
		   part.span.end > u64(len(view.text)) {return .Invalid_Value}
		spelling := view.text[int(part.span.start):int(part.span.end)]
		if spelling != "_" {
			if input.diagnostics == nil {return retained_uncovered_node(input, report)}
			prefix, suffix := "'", "' declared but not used"
			if len(spelling) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
			message := make([]u8, len(prefix) + len(spelling) + len(suffix), input.scratch)
			if message == nil {return .Allocation_Failed}
			at := copy(message, prefix)
			at += copy(message[at:], spelling)
			at += copy(message[at:], suffix)
			record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = part.span, message = string(message[:at]),
			})
			delete(message, input.scratch)
			if record_error != .None {return record_error}
		}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_check_statement_sequence :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, child: syntax.Node_ID, nonempty_count: int) -> Error {
	nested := input
	in_defer := false
	block, block_error := syntax.node(input.tree, input.node)
	if block_error != .None {return .Invalid_Value}
	for parent := block.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return .Invalid_Value}
		if ancestor.kind == .Procedure_Expression {break}
		if ancestor.kind == .Defer_Statement {in_defer = true}
		parent = ancestor.parent
	}
	remaining := nonempty_count
	for current := child; current != 0; {
		nested.node = current
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return .Invalid_Value}
		constant, constant_error := retained_body_constant_statement(nested, current)
		if constant_error != .None {return constant_error}
		if node.kind != .Empty_Statement && !constant {remaining -= 1}
		terminal := current
		terminal_node := node
		for terminal_node.kind == .Checking_Statement {
			_, body, body_error := retained_checking_statement_parts(input.tree, input.snapshot, terminal)
			if body_error == .Uncovered_Construct {return retained_uncovered_node(nested, report)}
			if body_error != .None {return body_error}
			terminal = body
			terminal_node, node_error = syntax.node(input.tree, terminal)
			if node_error != .None {return .Invalid_Value}
		}
		if terminal_node.kind == .Return_Statement && remaining > 0 && !in_defer {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = terminal_node.span,
				message = "Statements after this 'return' are never executed",
			}); error != .None {return error}
		}
		labeled_branch := false
		if terminal_node.kind == .Branch_Statement && remaining > 0 {
			operator, operator_error := syntax.first_child(input.tree, terminal)
			if operator_error != .None || operator == 0 {return .Invalid_Value}
			label, label_error := syntax.next_sibling(input.tree, operator)
			if label_error != .None {return .Invalid_Value}
			if label != 0 {
				operator_node, operator_node_error := syntax.node(input.tree, operator)
				if operator_node_error != .None || operator_node.kind != .Operator ||
				   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
				token, token_error := syntax.token(input.tree, operator_node.tokens.start)
				if token_error != .None {return .Invalid_Value}
				if token.kind != .Kw_Break && token.kind != .Kw_Continue {
					return retained_uncovered_node(nested, report)
				}
				if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
				message := "Statements after this 'break' are never executed"
				if token.kind == .Kw_Continue {message = "Statements after this 'continue' are never executed"}
				if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM010", severity = .Error, primary = terminal_node.span, message = message,
				}); error != .None {return error}
				labeled_branch = true
			}
		}
		before := 0
		if input.diagnostics != nil {before = input.diagnostics.message_count}
		if error := check_retained_statement(nested, report); error != .None {return error}
		if terminal_node.kind == .Expression_Statement && remaining > 0 && input.control_flow != nil {
			flow := (^Retained_Control_Flow_Data)(input.control_flow)
			for statement in flow.statements {
				if statement.node != terminal || !statement.terminates {continue}
				if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
				if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM010", severity = .Error, primary = terminal_node.span,
					message = "Statements after a diverging procedure call are never executed",
				}); error != .None {return error}
				break
			}
		}
		if terminal_node.kind == .Branch_Statement && remaining > 0 && !labeled_branch &&
		   (input.diagnostics == nil || input.diagnostics.message_count == before) {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			operator, operator_error := syntax.first_child(input.tree, terminal)
			if operator_error != .None || operator == 0 {return .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator ||
			   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
			token, token_error := syntax.token(input.tree, operator_node.tokens.start)
			if token_error != .None {return .Invalid_Value}
			message := "Statements after this 'break' are never executed"
			if token.kind == .Kw_Continue {message = "Statements after this 'continue' are never executed"}
			if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = terminal_node.span, message = message,
			}); error != .None {return error}
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return .Invalid_Value}
		current = next
	}
	return .None
}
