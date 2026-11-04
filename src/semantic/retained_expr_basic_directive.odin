package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_caller_expression_call :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, arguments: syntax.Node_ID) -> (Retained_Operand, Error) {
	for parent := node.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return {}, .Invalid_Value}
		if ancestor.kind == .Parameter_Declaration {return retained_expr_uncovered(input, report)}
		if ancestor.kind == .Procedure_Expression {break}
		parent = ancestor.parent
	}
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None {return {}, .Invalid_Value}
	if first != 0 {
		next, next_error := syntax.next_sibling(input.tree, first)
		argument, argument_error := syntax.node(input.tree, first)
		if next_error != .None || argument_error != .None {return {}, .Invalid_Value}
		if next != 0 || argument.kind == .Identifier_Expression {return retained_expr_uncovered(input, report)}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = argument.span,
		                              message = "'#caller_expression' expected an identifier"}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	}
	data := (^Retained_Checker_Data)(input.checker)
	type, type_error := retained_typed_basic(data.artifact, .String)
	if type_error != .None {return {}, type_error}
	return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_expr_basic_directive :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	hash_id, hash_error := syntax.first_child(input.tree, input.node)
	if hash_error != .None || hash_id == 0 {return {}, .Invalid_Value}
	name_id, name_error := syntax.next_sibling(input.tree, hash_id)
	if name_error != .None || name_id == 0 {return {}, .Invalid_Value}
	after_name, after_error := syntax.next_sibling(input.tree, name_id)
	hash, hash_node_error := syntax.node(input.tree, hash_id)
	name, name_node_error := syntax.node(input.tree, name_id)
	view, view_error := source.view(input.snapshot)
	if after_error != .None || after_name != 0 || hash_node_error != .None || name_node_error != .None ||
	   view_error != .None || hash.kind != .Operator || name.kind != .Name ||
	   u64(hash.tokens.end) != u64(hash.tokens.start) + 1 ||
	   name.span.file != view.file || name.span.end < name.span.start || name.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, hash.tokens.start)
	if token_error != .None || token.span != hash.span || token.kind != .Hash {return {}, .Invalid_Value}
	spelling := view.text[int(name.span.start):int(name.span.end)]
	must_call := false
	switch spelling {
	case "file", "directory", "line":
		return retained_source_location_directive(input, report, node, hash.span, spelling)
	case "procedure":
		return retained_procedure_directive(input, report, node, hash.span)
	case "caller_expression":
		parent := node.parent
		for parent != 0 {
			ancestor, ancestor_error := syntax.node(input.tree, parent)
			if ancestor_error != .None {return {}, .Invalid_Value}
			if ancestor.kind == .Parameter_Declaration {return retained_expr_uncovered(input, report)}
			if ancestor.kind == .Procedure_Expression {break}
			parent = ancestor.parent
		}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		data := (^Retained_Checker_Data)(input.checker)
		type, type_error := retained_typed_basic(data.artifact, .String)
		if type_error != .None {return {}, type_error}
		finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = hash.span,
		                              message = "#caller_expression may only be used as a default argument parameter"}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return {mode = .Value, type = type, provenance = {input.node, node.span}}, .None
	case "caller_location", "branch_location", "location":
		return retained_expr_uncovered(input, report)
	case "assert", "defined", "config", "exists", "load", "load_hash", "load_directory", "load_or":
		must_call = true
	}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	if len(spelling) > max(int) - 48 {return {}, .Too_Large}
	message := make([]u8, len(spelling) + 48, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := 0
	if must_call {
		at += copy(message[at:], "'#")
		at += copy(message[at:], spelling)
		at += copy(message[at:], "' must be used as a call")
	} else {
		at += copy(message[at:], "Unknown directive: #")
		at += copy(message[at:], spelling)
	}
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = hash.span, message = string(message[:at])}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
