package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_unroll_finding :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, text: string) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	return retained_record_diagnostic(input.diagnostics, {code = "SEM020", severity = .Error, primary = span, message = text})
}

@(private="package")
retained_unroll_range_count :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, checked: Retained_Checked_Range) -> (i64, Error) {
	if checked.lower.mode != .Constant || checked.upper.mode != .Constant {
		return 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	if checked.lower.exact == 0 || checked.upper.exact == 0 ||
	   u64(checked.lower.exact) > u64(len(data.values)) ||
	   u64(checked.upper.exact) > u64(len(data.values)) {return 0, .Invalid_Constant}
	lower := data.values[int(checked.lower.exact)-1].value
	upper := data.values[int(checked.upper.exact)-1].value
	if lower.kind != .Integer || upper.kind != .Integer {return 0, retained_uncovered_node(input, report)}
	difference_storage, count_storage: [128]u8
	difference, difference_error := exact_binary(.Sub, upper, lower, {}, difference_storage[:], input.scratch)
	if difference_error == .Too_Small || difference_error == .Invalid_Kind {return 0, retained_uncovered_node(input, report)}
	if difference_error != .None {return 0, difference_error}
	if !checked.half_open {
		one := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1"}, {}, {}, {}}}
		difference, difference_error = exact_binary(.Add, difference, one, {}, count_storage[:], input.scratch)
		if difference_error == .Too_Small || difference_error == .Invalid_Kind {return 0, retained_uncovered_node(input, report)}
		if difference_error != .None {return 0, difference_error}
	}
	depth, known := parse_decimal_i64(difference.components[0].text)
	if !known || depth <= 0 {return 0, retained_uncovered_node(input, report)}
	return depth, .None
}

@(private="package")
retained_unroll_depth :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, depth: i64) -> (int, Error) {
	if depth <= 0 {return 0, retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return 0, .Invalid_Value}
	ancestor_unroll: syntax.Node_ID
	for parent := node.parent; parent != 0; {
		ancestor, ancestor_error := syntax.node(input.tree, parent)
		if ancestor_error != .None {return 0, .Invalid_Value}
		if ancestor.kind == .Procedure_Expression {break}
		if ancestor.kind == .Unroll_For_Statement {ancestor_unroll = parent; break}
		parent = ancestor.parent
	}
	prior := 0
	if input.lexical_body != nil {
		body := (^Retained_Lexical_Body_Data)(input.lexical_body)
		if body.tree != input.tree || body.snapshot != input.snapshot {return 0, .Invalid_Value}
		if body.unroll_node != ancestor_unroll {return 0, retained_uncovered_node(input, report)}
		prior = body.unroll_depth
	} else if ancestor_unroll != 0 {
		return 0, retained_uncovered_node(input, report)
	}
	if prior < 0 || prior >= 1024 || (prior == 0) != (ancestor_unroll == 0) {return 0, .Invalid_Value}
	multiplier := max(prior, 1)
	if depth < i64((1024 + multiplier - 1) / multiplier) {return int(depth) * multiplier, .None}
	if input.diagnostics == nil {return 0, retained_uncovered_node(input, report)}
	hash, hash_error := syntax.first_child(input.tree, input.node)
	if hash_error != .None || hash == 0 {return 0, .Invalid_Value}
	name, name_error := syntax.next_sibling(input.tree, hash)
	if name_error != .None || name == 0 {return 0, .Invalid_Value}
	name_node, name_node_error := syntax.node(input.tree, name)
	if name_node_error != .None || name_node.kind != .Name {return 0, .Invalid_Value}
	digits: [32]u8
	number := render_u64(u64(depth), digits[:])
	buffer: [192]u8
	prefix := "'#unroll for' loop cannot be inlined as it exceeds the maximum '#unroll for' depth ("
	if prior > 0 {prefix = "Nested '#unroll for' loop cannot be inlined as it exceeds the maximum '#unroll for' depth ("}
	at := copy(buffer[:], prefix)
	at += copy(buffer[at:], number)
	at += copy(buffer[at:], " levels >= 1024 maximum levels)")
	notes := [1]string{"\tUse a normal 'for' loop instead by removing the 'inline' prefix"}
	span := node.span
	span.start = name_node.span.start
	finding := diagnostic.Message{code = "SEM020", severity = .Error, primary = span, message = string(buffer[:at]), notes = notes[:]}
	if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return 0, error}
	return 0, retained_uncovered_node(input, report)
}

@(private="package")
Retained_Unroll_Bindings :: struct {
	names: [2]string,
	spans: [2]source.Span,
	count: int,
}

@(private="package")
retained_unroll_bindings :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, bindings: syntax.Node_ID) -> (Retained_Unroll_Bindings, Error) {
	result: Retained_Unroll_Bindings
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return result, .Invalid_Value}
	if bindings != 0 {
		name, name_error := syntax.first_child(input.tree, bindings)
		if name_error != .None {return result, .Invalid_Value}
		for name != 0 {
			if result.count == len(result.names) {return result, retained_uncovered_node(input, report)}
			node, node_error := syntax.node(input.tree, name)
			if node_error != .None || node.kind != .Name ||
			   u64(node.tokens.end) != u64(node.tokens.start) + 1 {return result, .Invalid_Value}
			token, token_error := syntax.token(input.tree, node.tokens.start)
			if token_error != .None || token.kind != .Identifier || token.span != node.span ||
			   node.span.file != view.file || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
				return result, .Invalid_Value
			}
			result.names[result.count] = view.text[int(node.span.start):int(node.span.end)]
			result.spans[result.count] = node.span
			if result.names[result.count] == "" {return result, .Invalid_Value}
			if result.count > 0 && result.names[result.count] != "_" && result.names[result.count] == result.names[0] {
				return result, retained_uncovered_node(input, report)
			}
			result.count += 1
			name, name_error = syntax.next_sibling(input.tree, name)
			if name_error != .None {return result, .Invalid_Value}
		}
	}
	return result, .None
}

@(private="package")
retained_unroll_body :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, bindings: Retained_Unroll_Bindings, expression: syntax.Node_ID, value_type: Type_ID, depth: int) -> Error {
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	body, body_error := syntax.next_sibling(input.tree, expression)
	if body_error != .None || body == 0 {return .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, body)
	if after_error != .None || after != 0 {return .Invalid_Value}
	body_node, body_node_error := syntax.node(input.tree, body)
	if body_node_error != .None {return .Invalid_Value}
	if body_node.kind != .Block_Statement && body_node.kind != .Do_Body {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_note_lexical_scope(input, scope, input.node); proof_error != .None {return proof_error}
	index, index_error := retained_typed_basic(data.artifact, .Int)
	if index_error != .None {return index_error}
	types := [2]Type_ID{value_type, index}
	for i in 0..<bindings.count {
		if bindings.names[i] == "_" {continue}
		symbol, symbol_error := artifact_symbol(data.artifact, bindings.names[i], scope, .Variable, types[i], false, bindings.spans[i])
		if symbol_error != .None {return symbol_error}
		if register_error := retained_register_lexical_operand(input.checker, symbol, .Value); register_error != .None {
			return register_error
		}
	}
	nested := input
	nested.scope, nested.node, nested.expected_type, nested.unverified_local_usage = scope, body, 0, true
	if input.lexical_body != nil {
		lexical := (^Retained_Lexical_Body_Data)(input.lexical_body)
		previous_node, previous_depth := lexical.unroll_node, lexical.unroll_depth
		lexical.unroll_node, lexical.unroll_depth = input.node, depth
		defer {lexical.unroll_node, lexical.unroll_depth = previous_node, previous_depth}
		return retained_check_control_body(nested, report)
	}
	return retained_check_control_body(nested, report)
}

@(private="package")
retained_unroll_iterable :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, operand: Retained_Operand, amount: i64) -> (Type_ID, i64, Error) {
	if operand.mode != .Constant && operand.mode != .Value && operand.mode != .Variable {
		return 0, 0, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, operand.type)
	if base_error != .None {return 0, 0, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return 0, 0, info_error}
	basic, basic_error := retained_basic_info(data.artifact, operand.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return 0, 0, basic_error}
	if basic_error == .None && (basic.untyped == .String || basic.typed == .String || basic.typed == .String16) {
		if operand.mode != .Constant || amount != 0 {return 0, 0, retained_uncovered_node(input, report)}
		if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return 0, 0, .Invalid_Constant}
		exact := data.values[int(operand.exact) - 1].value
		length: int
		if exact.kind == .String {
			length = len(exact.string_value)
		} else if exact.kind == .String16 {
			length_error: Error
			length, length_error = exact_string16_len(exact)
			if length_error != .None {return 0, 0, length_error}
		} else {
			return 0, 0, retained_uncovered_node(input, report)
		}
		if length == 0 {return 0, 0, retained_uncovered_node(input, report)}
		rune_type, rune_error := retained_typed_basic(data.artifact, .Rune)
		if rune_error != .None {return 0, 0, rune_error}
		return rune_type, i64(length), .None
	}
	if info.elem_a == 0 {return 0, 0, retained_uncovered_node(input, report)}
	if (info.kind == .Slice || info.kind == .Array || info.kind == .Dynamic_Array ||
	    info.kind == .Fixed_Dynamic_Array) && amount > 0 {
		return info.elem_a, amount, .None
	}
	if info.kind == .Array && info.count > 0 && info.count <= u64(max(i64)) {
		return info.elem_a, i64(info.count), .None
	}
	return 0, 0, retained_uncovered_node(input, report)
}

@(private="package")
retained_unroll_iteration :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, amount: i64) -> Error {
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return .Invalid_Value}
	bindings: syntax.Node_ID
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Name_List {bindings = child}
		if node.kind == .Operator && u64(node.tokens.end) == u64(node.tokens.start) + 1 {
			token, token_error := syntax.token(input.tree, node.tokens.start)
			if token_error != .None {return .Invalid_Value}
			if token.kind == .Kw_In {
				expression, expression_error := syntax.next_sibling(input.tree, child)
				if expression_error != .None || expression == 0 {return .Invalid_Value}
				unwrapped, expression_node, unparen_error := retained_builtin_unparen(input.tree, expression)
				if unparen_error != .None {return unparen_error}
				nested := input
				nested.node, nested.expected_type = unwrapped, 0
				value_type: Type_ID
				count: i64
				if expression_node.kind == .Range_Expression {
					checked, range_error := retained_check_range(nested, report, true, true)
					if range_error != .None {return range_error}
					count, range_error = retained_unroll_range_count(input, report, checked)
					if range_error != .None {return range_error}
					value_type = checked.lower.type
				} else {
					operand, operand_error := check_retained_expression(nested, report)
					if operand_error != .None {return operand_error}
					value_type, count, operand_error = retained_unroll_iterable(input, report, operand, amount)
					if operand_error != .None {return operand_error}
				}
				names, names_error := retained_unroll_bindings(input, report, bindings)
				if names_error != .None {return names_error}
				depth, depth_error := retained_unroll_depth(input, report, count)
				if depth_error != .None {
					return depth_error
				}
				return retained_unroll_body(input, report, names, expression, value_type, depth)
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
	if arguments == 0 {return retained_unroll_iteration(input, report, 0)}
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
		if !below && !above {
			amount, amount_known := parse_decimal_i64(converted.components[0].text)
			if !amount_known {return retained_uncovered_node(input, report)}
			return retained_unroll_iteration(input, report, amount)
		}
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
