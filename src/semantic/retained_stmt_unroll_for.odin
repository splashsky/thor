package semantic

import "../source"
import "../syntax"

@(private="package")
retained_unroll_finding :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, text: string) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	return retained_record_diagnostic(input.diagnostics, {code = "SEM020", severity = .Error, primary = span, message = text})
}

@(private="package")
retained_unroll_iteration :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Operator && u64(node.tokens.end) == u64(node.tokens.start) + 1 {
			token, token_error := syntax.token(input.tree, node.tokens.start)
			if token_error != .None {return .Invalid_Value}
			if token.kind == .Kw_In {
				expression, expression_error := syntax.next_sibling(input.tree, child)
				if expression_error != .None || expression == 0 {return .Invalid_Value}
				unwrapped, expression_node, unparen_error := retained_builtin_unparen(input.tree, expression)
				if unparen_error != .None {return unparen_error}
				if expression_node.kind != .Range_Expression {return retained_uncovered_node(input, report)}
				nested := input
				nested.node, nested.expected_type = unwrapped, 0
				_, range_error := retained_check_range(nested, report, true, true)
				if range_error != .None {return range_error}
				return retained_uncovered_node(input, report)
			}
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return .Invalid_Value}
	}
	return .Invalid_Value
}

@(private="package")
retained_stmt_unroll_for :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	arguments: syntax.Node_ID
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Argument_List {arguments = child; break}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return .Invalid_Value}
	}
	if arguments == 0 {return retained_unroll_iteration(input, report)}
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None || first == 0 {return .Invalid_Value}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None {return .Invalid_Value}
	if second != 0 {
		node, node_error := syntax.node(input.tree, second)
		if node_error != .None {return .Invalid_Value}
		finding_error := retained_unroll_finding(input, report, node.span, "#unroll only supports a single argument for the unroll per loop amount")
		if finding_error != .None {return finding_error}
	}
	first_node, node_error := syntax.node(input.tree, first)
	if node_error != .None {return .Invalid_Value}
	if first_node.kind == .Named_Argument {
		error := retained_unroll_finding(input, report, first_node.span, "#unroll does not yet support named arguments")
		if error != .None {return error}
		_, value, named_error := retained_named_call_argument(input, first)
		if named_error != .None {return retained_uncovered_node(input, report)}
		first = value
		first_node, node_error = syntax.node(input.tree, first)
		if node_error != .None {return .Invalid_Value}
	}
	nested := input
	nested.node, nested.expected_type = first, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return error}
	if operand.mode == .Invalid || operand.type == 0 {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	is_constant_integer := false
	value: Exact_Value
	if operand.mode == .Constant {
		class, class_error := retained_value_class(data.artifact, operand.type)
		if class_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
		if class_error != .None {return class_error}
		is_constant_integer = class == .Integer
		if is_constant_integer {
			if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return .Invalid_Constant}
			value = data.values[int(operand.exact)-1].value
			if value.kind != .Integer {return retained_uncovered_node(input, report)}
		}
	} else {
		#partial switch operand.mode {
		case .Value, .Variable, .Context, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return retained_uncovered_node(input, report)
		}
	}
	prefix, suffix, detail := "", "", ""
	buffer: []u8
	digits: [64]u8
	defer if buffer != nil {delete(buffer, input.scratch)}
	if !is_constant_integer {
		if first_node.span.end < first_node.span.start || first_node.span.end - first_node.span.start > u64(max(int)) {
			return .Invalid_Value
		}
		buffer = make([]u8, max(1, int(first_node.span.end - first_node.span.start)), input.scratch)
		if buffer == nil {return .Allocation_Failed}
		detail, error = retained_simple_expression_text(input, first, buffer)
		if error == .Invalid_Kind {return retained_uncovered_node(input, report)}
		if error != .None {return error}
		prefix, suffix = "Expected a constant integer for #unroll, got '", "'"
	} else {
		destination, destination_error := retained_exact_destination(input.description, .Int)
		if destination_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
		if destination_error != .None {return destination_error}
		converted, convert_error := exact_convert(value, destination, digits[:], input.scratch)
		if convert_error == .Overflow || convert_error == .Truncates {return retained_uncovered_node(input, report)}
		if convert_error != .None {return convert_error}
		zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1"}, {}, {}, {}}}
		limit := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1024"}, {}, {}, {}}}
		below, below_error := exact_compare(.Less, converted, zero, input.scratch)
		if below_error != .None {return below_error}
		above, above_error := exact_compare(.Greater, converted, limit, input.scratch)
		if above_error != .None {return above_error}
		if !below && !above {return retained_unroll_iteration(input, report)}
		detail = converted.components[0].text
		if below {
			prefix = "Expected a constant integer >= 1 for #unroll, got "
		} else {
			prefix, suffix = "Too large of a value for #unroll, got ", ", expected <= 1024"
		}
	}
	if len(detail) > max(int) - len(prefix) || len(suffix) > max(int) - len(prefix) - len(detail) {return .Too_Large}
	text := make([]u8, len(prefix) + len(detail) + len(suffix), input.scratch)
	if text == nil {return .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], detail)
	at += copy(text[at:], suffix)
	if finding_error := retained_unroll_finding(input, report, first_node.span, string(text[:at])); finding_error != .None {
		return finding_error
	}
	return retained_uncovered_node(input, report)
}
