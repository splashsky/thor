package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"

@(require_results)
retained_definition_used :: proc(checker: Retained_Checker, index: int) -> (bool, Error) {
	if checker == nil || index < 0 {return false, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	for used in data.used_definitions {
		if used == index {return true, .None}
	}
	return false, .None
}

@(private="package", require_results)
retained_config_boolean :: proc(value: string) -> (bool, bool) {
	if len(value) != 1 && len(value) != 4 && len(value) != 5 {return false, false}
	lower: [5]u8
	for i in 0..<len(value) {
		byte := value[i]
		if byte >= 'A' && byte <= 'Z' {byte += 'a' - 'A'}
		lower[i] = byte
	}
	switch string(lower[:len(value)]) {
	case "t", "true": return true, true
	case "f", "false": return false, true
	}
	return false, false
}

@(private="package", require_results)
retained_config_decimal :: proc(input: Retained_Check_Input, value: string) -> (Exact_ID, Error) {
	negative := value[0] == '-'
	magnitude := value[1:] if negative else value
	if len(magnitude) == 0 {return 0, .Uncovered_Construct}
	for byte in magnitude {
		if byte < '0' || byte > '9' {return 0, .Uncovered_Construct}
	}
	digits := make([]u8, len(magnitude), input.scratch)
	if digits == nil {return 0, .Allocation_Failed}
	defer delete(digits, input.scratch)
	for i in 0..<len(magnitude) {
		digits[i] = magnitude[i] - '0'
	}
	output := make([]u8, max(16, len(value)), input.scratch)
	if output == nil {return 0, .Allocation_Failed}
	defer delete(output, input.scratch)
	number := literal.Number{kind = .Integer, base = 10, digits = digits}
	exact, error := exact_number(number, false, output, input.scratch)
	if error != .None {return 0, error}
	if negative {
		negated := make([]u8, max(16, len(value)), input.scratch)
		if negated == nil {return 0, .Allocation_Failed}
		defer delete(negated, input.scratch)
		exact, error = exact_unary(.Negate, exact, {}, negated, input.scratch)
		if error != .None {return 0, error}
		return retained_store_exact((^Retained_Checker_Data)(input.checker), 0, exact)
	}
	return retained_store_exact((^Retained_Checker_Data)(input.checker), 0, exact)
}

@(private="package")
retained_decl_config :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Call_Expression {return {}, .Invalid_Value}
	callee, callee_error := syntax.first_child(input.tree, input.node)
	if callee_error != .None || callee == 0 {return {}, .Invalid_Value}
	arguments, arguments_error := syntax.next_sibling(input.tree, callee)
	if arguments_error != .None || arguments == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, arguments)
	callee_node, callee_node_error := syntax.node(input.tree, callee)
	arguments_node, arguments_node_error := syntax.node(input.tree, arguments)
	view, view_error := source.view(input.snapshot)
	if next_error != .None || next != 0 || callee_node_error != .None || arguments_node_error != .None ||
	   view_error != .None || callee_node.kind != .Basic_Directive || arguments_node.kind != .Argument_List {
		return {}, .Invalid_Value
	}
	hash, hash_error := syntax.first_child(input.tree, callee)
	if hash_error != .None || hash == 0 {return {}, .Invalid_Value}
	directive, directive_error := syntax.next_sibling(input.tree, hash)
	if directive_error != .None || directive == 0 {return {}, .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, directive)
	hash_node, hash_node_error := syntax.node(input.tree, hash)
	directive_node, directive_node_error := syntax.node(input.tree, directive)
	if next_error != .None || next != 0 || hash_node_error != .None || directive_node_error != .None ||
	   hash_node.kind != .Operator || directive_node.kind != .Name ||
	   u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 ||
	   directive_node.span.file != view.file || directive_node.span.end < directive_node.span.start ||
	   directive_node.span.end > u64(len(view.text)) ||
	   view.text[int(directive_node.span.start):int(directive_node.span.end)] != "config" {
		return {}, .Invalid_Value
	}
	hash_token, hash_token_error := syntax.token(input.tree, hash_node.tokens.start)
	if hash_token_error != .None || hash_token.kind != .Hash || hash_token.span != hash_node.span {
		return {}, .Invalid_Value
	}
	name, name_error := syntax.first_child(input.tree, arguments)
	if name_error != .None {return {}, .Invalid_Value}
	if name == 0 {return retained_expr_uncovered(input, report)}
	default_value, default_error := syntax.next_sibling(input.tree, name)
	if default_error != .None {return {}, .Invalid_Value}
	if default_value == 0 {return retained_expr_uncovered(input, report)}
	next, next_error = syntax.next_sibling(input.tree, default_value)
	if next_error != .None {return {}, .Invalid_Value}
	if next != 0 {return retained_expr_uncovered(input, report)}
	name_node, name_node_error := syntax.node(input.tree, name)
	if name_node_error != .None {return {}, .Invalid_Value}
	for name_node.kind == .Parenthesized_Expression {
		child, child_error := syntax.first_child(input.tree, name)
		if child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error = syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		name = child
		name_node, name_node_error = syntax.node(input.tree, name)
		if name_node_error != .None {return {}, .Invalid_Value}
	}
	if name_node.kind != .Identifier_Expression {
		return retained_directive_invalid_name(input, report, node, name_node, "config")
	}
	if u64(name_node.tokens.end) != u64(name_node.tokens.start) + 1 {return {}, .Invalid_Value}
	name_token, token_error := syntax.token(input.tree, name_node.tokens.start)
	if token_error != .None || name_token.span != name_node.span {return {}, .Invalid_Value}
	if name_token.kind != .Identifier {
		return retained_directive_invalid_name(input, report, node, name_node, "config")
	}
	if name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {return {}, .Invalid_Value}
	spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
	default_input := input
	default_input.node, default_input.expected_type = default_value, 0
	operand, expression_error := check_retained_expression(default_input, report)
	if expression_error != .None {return {}, expression_error}
	if operand.mode != .Constant {
		if (operand.mode != .Variable && operand.mode != .Value) || operand.type == 0 || input.diagnostics == nil {
			return retained_expr_uncovered(input, report)
		}
		current := default_value
		default_node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		for default_node.kind == .Parenthesized_Expression {
			child, child_error := syntax.first_child(input.tree, current)
			if child_error != .None || child == 0 {return {}, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, child)
			if after_error != .None || after != 0 {return {}, .Invalid_Value}
			current = child
			default_node, node_error = syntax.node(input.tree, current)
			if node_error != .None {return {}, .Invalid_Value}
		}
		finding := diagnostic.Message{
			code = "SEM010", severity = .Error, primary = default_node.span,
			message = "'#config' default value must be a constant",
		}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	data := (^Retained_Checker_Data)(input.checker)
	if operand.type == 0 || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return {}, .Invalid_Value
	}
	for definition, index in input.options.definitions {
		if definition.name != spelling {continue}
		value := definition.value
		if len(value) == 0 {return {}, .Invalid_Value}
		parsed, boolean := retained_config_boolean(value)
		exact: Exact_Value
		stored := Exact_ID(0)
		untyped: Retained_Untyped_Kind
		if boolean {
			exact, untyped = exact_bool(parsed), .Bool
		} else {
			first := value[0]
			if first == '+' {
				return retained_expr_uncovered(input, report)
			}
			if first == '-' || first >= '0' && first <= '9' {
				stored, error = retained_config_decimal(input, value)
				if error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
				if error != .None {return {}, error}
				untyped = .Integer
			} else {
				if len(value) > 1 && first == '\'' && value[len(value) - 1] == '\'' {
					value = value[1:len(value) - 1]
				}
				exact, untyped = exact_string(value), .String
			}
		}
		operand.type, error = retained_untyped_basic(data.artifact, untyped)
		if error != .None {return {}, error}
		if stored == 0 {
			stored, error = retained_store_exact(data, 0, exact)
			if error != .None {return {}, error}
		}
		operand.exact = stored
		used, used_error := retained_definition_used(input.checker, index)
		if used_error != .None {return {}, used_error}
		if !used {
			if len(data.used_definitions) == max(int) {return {}, .Too_Large}
			if reserve(&data.used_definitions, len(data.used_definitions) + 1) != nil {return {}, .Allocation_Failed}
			append(&data.used_definitions, index)
		}
		break
	}
	operand.symbol, operand.builtin = 0, 0
	operand.provenance = {input.node, node.span}
	return operand, .None
}
