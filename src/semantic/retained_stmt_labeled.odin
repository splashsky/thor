package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_stmt_labeled :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.lexical_body == nil || input.control_flow == nil {return retained_uncovered_node(input, report)}
	declaration, declaration_error := syntax.first_child(input.tree, input.node)
	if declaration_error != .None || declaration == 0 {return .Invalid_Value}
	target, target_error := syntax.next_sibling(input.tree, declaration)
	if target_error != .None || target == 0 {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, target)
	declaration_node, declaration_node_error := syntax.node(input.tree, declaration)
	target_node, target_node_error := syntax.node(input.tree, target)
	if next_error != .None || next != 0 || declaration_node_error != .None ||
	   declaration_node.kind != .Label_Declaration || target_node_error != .None {return .Invalid_Value}
	if target_node.kind != .For_Statement && target_node.kind != .Range_For_Statement &&
	   target_node.kind != .Switch_Statement && target_node.kind != .Type_Switch_Statement && target_node.kind != .If_Statement &&
	   target_node.kind != .Block_Statement {return retained_uncovered_node(input, report)}
	name, name_error := syntax.first_child(input.tree, declaration)
	if name_error != .None || name == 0 {return .Invalid_Value}
	colon, colon_error := syntax.next_sibling(input.tree, name)
	if colon_error != .None || colon == 0 {return .Invalid_Value}
	extra, extra_error := syntax.next_sibling(input.tree, colon)
	name_node, name_node_error := syntax.node(input.tree, name)
	colon_node, colon_node_error := syntax.node(input.tree, colon)
	view, view_error := source.view(input.snapshot)
	if extra_error != .None || extra != 0 || name_node_error != .None ||
	   colon_node_error != .None || colon_node.kind != .Operator || view_error != .None ||
	   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) ||
	   u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return .Invalid_Value}
	token, token_error := syntax.token(input.tree, colon_node.tokens.start)
	if token_error != .None || token.kind != .Colon || token.span != colon_node.span {return .Invalid_Value}
	if name_node.kind != .Name {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM021", severity = .Error, primary = name_node.span,
			message = "A label's name must be an identifier",
		}); error != .None {return error}
		nested := input
		nested.node = target
		return check_retained_statement(nested, report)
	}
	text := view.text[int(name_node.span.start):int(name_node.span.end)]
	if text == "" {return retained_uncovered_node(input, report)}
	if text == "_" {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM021", severity = .Error, primary = name_node.span,
			message = "A label's name cannot be a blank identifier",
		}); error != .None {return error}
		nested := input
		nested.node = target
		return check_retained_statement(nested, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	for prior in body.labels {
		prior_name, prior_error := symbol_name(data.artifact, prior.symbol)
		if prior_error != .None {return prior_error}
		if prior_name != text {continue}
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		prefix, suffix := "Duplicate label with the name '", "'"
		if len(text) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
		message := make([]u8, len(prefix) + len(text) + len(suffix), input.scratch)
		if message == nil {return .Allocation_Failed}
		at := copy(message, prefix)
		at += copy(message[at:], text)
		at += copy(message[at:], suffix)
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM021", severity = .Error, primary = name_node.span, message = string(message[:at]),
		})
		delete(message, input.scratch)
		if record_error != .None {return record_error}
		break
	}
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	symbol, symbol_error := artifact_symbol(data.artifact, text, scope, .Label, 0, false, name_node.span)
	if symbol_error != .None {return symbol_error}
	if body.labels == nil {
		labels, allocation_error := make([dynamic]Retained_Lexical_Label, 0, 0, input.scratch)
		if allocation_error != nil {return .Allocation_Failed}
		body.labels = labels
	}
	if len(body.labels) == max(int) {return .Too_Large}
	if reserve(&body.labels, len(body.labels) + 1) != nil {return .Allocation_Failed}
	append(&body.labels, Retained_Lexical_Label{symbol, target})
	if proof_error := retained_body_note_lexical_scope(input, scope, input.node); proof_error != .None {
		return proof_error
	}
	nested := input
	nested.scope, nested.node = scope, target
	return check_retained_statement(nested, report)
}
