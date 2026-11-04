package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_directive_arity :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, arguments: syntax.Node_ID, name: string, minimum, maximum: u64) -> (bool, Retained_Operand, Error) {
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None {return false, {}, .Invalid_Value}
	count: u64
	for argument := first; argument != 0; {
		if count == max(u64) {return false, {}, .Too_Large}
		count += 1
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return false, {}, .Invalid_Value}
		argument = next
	}
	if count >= minimum && count <= maximum {return false, {}, .None}
	if input.diagnostics == nil {return true, {}, retained_uncovered_node(input, report)}
	if (name == "assert" || name == "panic") && first != 0 {
		first_input := input
		first_input.node, first_input.expected_type = first, 0
		operand, error := check_retained_expression(first_input, report)
		if error != .None {return true, {}, error}
		if (operand.mode != .Constant && operand.mode != .Variable && operand.mode != .Value) || operand.type == 0 {
			return true, {}, retained_uncovered_node(input, report)
		}
	}
	digits: [32]u8
	number := render_u64(count, digits[:])
	buffer: [128]u8
	at := copy(buffer[:], "'#")
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], "' expects ")
	if minimum != maximum {
		at += copy(buffer[at:], "1 or 2 arguments, got " if name == "load" else "either 1 or 2 arguments, got ")
	} else {
		if minimum == 1 {
			at += copy(buffer[at:], "1 argument, got ")
		} else {
			at += copy(buffer[at:], "2 argument, got " if name == "load_hash" || name == "hash" else "2 arguments, got ")
		}
	}
	at += copy(buffer[at:], number)
	primary := node.span
	if name == "load" || name == "load_hash" || name == "load_directory" || name == "exists" || name == "hash" {
		if first != 0 && name != "exists" {
			argument, argument_error := syntax.node(input.tree, first)
			if argument_error != .None {return false, {}, .Invalid_Value}
			primary = argument.span
		} else {
			list, list_error := syntax.node(input.tree, arguments)
			if list_error != .None || list.tokens.end <= list.tokens.start {return false, {}, .Invalid_Value}
			close, close_error := syntax.token(input.tree, list.tokens.end - 1)
			if close_error != .None || close.kind != .Close_Paren {return false, {}, .Invalid_Value}
			primary = close.span
			primary.end = primary.start
		}
	}
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = primary, message = string(buffer[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return true, {}, error}
	return true, {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package", require_results)
retained_directive_argument_description :: proc(input: Retained_Check_Input, node: syntax.Node) -> (string, bool, Error) {
	#partial switch node.kind {
	case .Identifier_Expression:
		if u64(node.tokens.end) != u64(node.tokens.start) + 1 {return "", false, .Invalid_Value}
		token, error := syntax.token(input.tree, node.tokens.start)
		if error != .None || token.span != node.span {return "", false, .Invalid_Value}
		#partial switch token.kind {
		case .Kw_Context: return "implicit", true, .None
		case .Kw_Typeid: return "typeid", true, .None
		}
	case .Literal_Expression:
		if u64(node.tokens.end) != u64(node.tokens.start) + 1 {return "", false, .Invalid_Value}
		token, error := syntax.token(input.tree, node.tokens.start)
		if error != .None || token.span != node.span {return "", false, .Invalid_Value}
		#partial switch token.kind {
		case .Undefined: return "uninitialized value", true, .None
		case .Integer, .Float, .Imaginary, .Rune, .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
			return "basic literal", true, .None
		}
	case .Binary_Expression: return "binary expression", true, .None
	case .Unary_Expression:
		token, error := syntax.token(input.tree, node.tokens.start)
		if error != .None {return "", false, .Invalid_Value}
		if token.kind == .Kw_Auto_Cast {return "auto_cast", true, .None}
		return "unary expression", true, .None
	case .Call_Expression: return "call expression", true, .None
	case .Selector_Expression: return "selector expression", true, .None
	case .Index_Expression: return "index expression", true, .None
	case .Slice_Expression: return "slice expression", true, .None
	case .Implicit_Selector_Expression: return "implicit selector expression", true, .None
	case .Dereference_Expression: return "dereference expression", true, .None
	case .Type_Assertion_Expression: return "type assertion", true, .None
	case .Or_Else_Expression: return "or_else expression", true, .None
	case .Basic_Directive: return "basic directive", true, .None
	}
	return "", false, .None
}

@(private="package")
retained_directive_invalid_name :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node, argument: syntax.Node, directive: string) -> (Retained_Operand, Error) {
	description, described, description_error := retained_directive_argument_description(input, argument)
	if description_error != .None {return {}, description_error}
	if !described || input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	buffer: [192]u8
	at := copy(buffer[:], "'#")
	at += copy(buffer[at:], directive)
	at += copy(buffer[at:], "' expects an identifier")
	if directive == "defined" {at += copy(buffer[at:], " or selector expression")}
	at += copy(buffer[at:], ", got ")
	at += copy(buffer[at:], description)
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span, message = string(buffer[:at])}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_defined_context :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, arguments: syntax.Node_ID) -> (Retained_Operand, Error) {
	argument, argument_error := syntax.first_child(input.tree, arguments)
	if argument_error != .None || argument == 0 {return {}, .Invalid_Value}
	current, node_error := syntax.node(input.tree, argument)
	if node_error != .None {return {}, .Invalid_Value}
	for current.kind == .Parenthesized_Expression {
		child, child_error := syntax.first_child(input.tree, argument)
		if child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		argument = child
		current, node_error = syntax.node(input.tree, argument)
		if node_error != .None {return {}, .Invalid_Value}
	}
	if current.kind == .Identifier_Expression {
		if u64(current.tokens.end) != u64(current.tokens.start) + 1 {return {}, .Invalid_Value}
		token, token_error := syntax.token(input.tree, current.tokens.start)
		if token_error != .None || token.span != current.span {return {}, .Invalid_Value}
		if token.kind != .Identifier {return retained_directive_invalid_name(input, report, node, current, "defined")}
	} else if current.kind != .Selector_Expression {
		return retained_directive_invalid_name(input, report, node, current, "defined")
	}
	outside, outside_error := retained_proven_outside_procedure(input, node)
	if outside_error != .None {return {}, outside_error}
	if !outside || input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	finding := diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span,
		message = "'#defined' is only allowed within a procedure, prefer the replacement '#config(NAME, default_value)'",
	}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
