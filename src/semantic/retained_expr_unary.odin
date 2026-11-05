package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
Retained_Unary_Failure :: enum {
	Non_Numeric,
	Non_Boolean,
	Non_Bitwise,
	Untyped_Complement,
	Unsigned_Negation,
}

@(private="package", require_results)
retained_simple_expression_text :: proc(input: Retained_Check_Input, id: syntax.Node_ID, output: []u8) -> (string, Error) {
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return "", .Invalid_Value}
	closings := 0
	at := 0
	current := id
	for {
		node, error := syntax.node(input.tree, current)
		if error != .None {return "", .Invalid_Value}
		if node.kind == .Parenthesized_Expression {
			if at == len(output) || closings == max(int) {return "", .Too_Small}
			output[at] = '('
			at += 1
			closings += 1
			child, child_error := syntax.first_child(input.tree, current)
			if child_error != .None || child == 0 {return "", .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, child)
			if next_error != .None || next != 0 {return "", .Invalid_Value}
			current = child
		} else if node.kind == .Unary_Expression {
			operator_id, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator_id == 0 {return "", .Invalid_Value}
			operator_node, node_error := syntax.node(input.tree, operator_id)
			if node_error != .None || operator_node.kind != .Operator ||
			   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return "", .Invalid_Value}
			operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
			if token_error != .None || operator.span != operator_node.span {return "", .Invalid_Value}
			#partial switch operator.kind {
			case .Add, .Subtract, .Xor, .Not:
			case: return "", .Invalid_Kind
			}
			if operator.span.end < operator.span.start || operator.span.end > u64(len(view.text)) {
				return "", .Invalid_Value
			}
			text := view.text[int(operator.span.start):int(operator.span.end)]
			if len(text) > len(output) - at {return "", .Too_Small}
			at += copy(output[at:], text)
			child, child_error := syntax.next_sibling(input.tree, operator_id)
			if child_error != .None || child == 0 {return "", .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, child)
			if next_error != .None || next != 0 {return "", .Invalid_Value}
			current = child
		} else {
			if node.kind != .Literal_Expression && node.kind != .Identifier_Expression {return "", .Invalid_Kind}
			if node.span.end < node.span.start || node.span.end > u64(len(view.text)) {return "", .Invalid_Value}
			text := view.text[int(node.span.start):int(node.span.end)]
			if len(text) > len(output) - at || closings > len(output) - at - len(text) {return "", .Too_Small}
			at += copy(output[at:], text)
			for _ in 0..<closings {output[at] = ')'; at += 1}
			return string(output[:at]), .None
		}
	}
}

@(private="package")
retained_unary_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, operator: syntax.Token, child: syntax.Node_ID, failure: Retained_Unary_Failure, integer: bool) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	child_node, child_error := syntax.node(input.tree, child)
	if child_error != .None || child_node.span.end < child_node.span.start ||
	   child_node.span.end - child_node.span.start > u64(max(int)) {return {}, .Invalid_Value}
	need_text := failure != .Non_Bitwise && (failure != .Non_Boolean || integer)
	spelling := ""
	buffer: []u8
	defer if buffer != nil {delete(buffer, input.scratch)}
	if need_text {
		buffer = make([]u8, max(1, int(child_node.span.end - child_node.span.start)), input.scratch)
		if buffer == nil {return {}, .Allocation_Failed}
		rendered, render_error := retained_simple_expression_text(input, child, buffer)
		if render_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if render_error != .None {return {}, render_error}
		spelling = rendered
	}
	prefix, suffix := "", ""
	switch failure {
	case .Non_Numeric:
		prefix = "Operator '+' is not allowed with '" if operator.kind == .Add else "Operator '-' is not allowed with '"
		suffix = "'"
	case .Non_Boolean:
		prefix = "Operator '!' is only allowed on boolean expressions"
		if integer {prefix = "\t\t'"; suffix = " == 0'?"}
	case .Non_Bitwise:
		prefix = "Operator '~' is only allowed with integers, booleans, or bit sets"
	case .Untyped_Complement:
		prefix, suffix = "Bitwise not cannot be applied to untyped constants '~", "'"
	case .Unsigned_Negation:
		prefix, suffix = "A unsigned constant cannot be negated '-", "'"
	}
	if len(spelling) > max(int) - len(prefix) || len(suffix) > max(int) - len(prefix) - len(spelling) {
		return {}, .Too_Large
	}
	size := len(prefix) + len(spelling) + len(suffix)
	text := make([]u8, max(1, size), input.scratch)
	if text == nil {return {}, .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], spelling)
	at += copy(text[at:], suffix)
	message := string(text[:at])
	notes: [3]string
	finding := diagnostic.Message{
		code = "SEM010", severity = .Error,
		primary = {operator.span.file, operator.span.start, operator.span.start},
		message = message,
	}
	if failure == .Non_Boolean && integer {
		notes = {"\tSuggestion: Did you mean to do one of the following?", message, "\t\tUse of the bitwise not operator '~'?"}
		finding.message = "Operator '!' is only allowed on boolean expressions"
		finding.notes = notes[:]
	}
	record_error := retained_record_diagnostic(input.diagnostics, finding)
	if record_error != .None {return {}, record_error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_expr_unary :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	operator_id, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator_id == 0 {return {}, .Invalid_Value}
	operator_node, node_error := syntax.node(input.tree, operator_id)
	if node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return {}, .Invalid_Value}
	operator, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None || operator.span != operator_node.span {return {}, .Invalid_Value}
	if operator.kind == .Kw_Auto_Cast {
		child, child_error := syntax.next_sibling(input.tree, operator_id)
		if child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		nested := input
		nested.node = child
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return {}, check_error}
		nonconstant, proof_error := retained_operand_nonconstant(input, operand, child)
		if proof_error != .None {return {}, proof_error}
		operand.optional_exit_statement, operand.call_falls_through = false, false
		if operand.mode == .No_Value {return retained_expr_uncovered(input, report)}
		if operand.mode != .Invalid && input.expected_type != 0 {
			operand, check_error = retained_cast_value(input, report, operand, input.expected_type, false)
			if check_error != .None {return {}, check_error}
		}
		operand.provenance = {input.node, node.span}
		operand.nonconstant_origin = input.node if nonconstant && operand.mode == .Value else 0
		return operand, .None
	}
	if operator.kind == .And {
		child, child_error := syntax.next_sibling(input.tree, operator_id)
		if child_error != .None || child == 0 {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, child)
		if next_error != .None || next != 0 {return {}, .Invalid_Value}
		nested := input
		nested.node, nested.expected_type = child, 0
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return {}, check_error}
		if operand.type == 0 {return retained_expr_uncovered(input, report)}
		if operand.mode != .Variable && operand.mode != .Map_Index {
			_, expression, expression_error := retained_builtin_unparen(input.tree, child)
			if expression_error != .None {return {}, expression_error}
			if expression.kind != .Composite_Expression || operand.mode != .Constant && operand.mode != .Value {
				return retained_expr_uncovered(input, report)
			}
		}
		checker := (^Retained_Checker_Data)(input.checker)
		data, data_error := artifact_data(checker.artifact)
		if data_error != .None {return {}, data_error}
		if operand.symbol != 0 {
			for field in data.bit_fields {
				if field.symbol == operand.symbol {return retained_expr_uncovered(input, report)}
			}
		}
		path: [65]Type_ID
		if !retained_type_proven(data, operand.type, &path, 0) {return retained_expr_uncovered(input, report)}
		pointer, pointer_error := artifact_pointer(checker.artifact, operand.type)
		if pointer_error != .None {return {}, pointer_error}
		mode := Addressing_Mode.Optional_Ok_Pointer if operand.mode == .Map_Index else Addressing_Mode.Value
		origin := input.node if operand.mode != .Map_Index else syntax.Node_ID(0)
		return {mode = mode, type = pointer, provenance = {input.node, node.span}, nonconstant_origin = origin}, .None
	}
	op: Exact_Unary
	#partial switch operator.kind {
	case .Add:      op = .Plus
	case .Subtract: op = .Negate
	case .Xor:      op = .Complement
	case .Not:      op = .Not
	case: return retained_expr_uncovered(input, report)
	}
	child, child_error := syntax.next_sibling(input.tree, operator_id)
	if child_error != .None || child == 0 {return {}, .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, child)
	if next_error != .None || next != 0 {return {}, .Invalid_Value}
	nested := input
	nested.node = child
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	nonconstant, proof_error := retained_operand_nonconstant(input, operand, child)
	if proof_error != .None {return {}, proof_error}
	operand.optional_exit_statement, operand.call_falls_through = false, false
	if operand.mode == .Invalid {
		return retained_expr_uncovered(input, report)
	}
	if operand.mode == .Type || operand.mode == .No_Value || operand.mode == .Generic_Record {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	allowed, allowed_error := retained_unary_allowed(data.artifact, operand.type, op)
	if allowed_error != .None {return {}, allowed_error}
	if !allowed {
		failure := Retained_Unary_Failure.Non_Numeric
		if op == .Not {failure = .Non_Boolean}
		if op == .Complement {failure = .Non_Bitwise}
		return retained_unary_error(input, report, node, operator, child, failure, class == .Integer)
	}
	basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
	if basic_error != .None {return {}, basic_error}
	options: Exact_Integer_Options
	if basic.untyped == .Invalid {
		destination, destination_error := retained_exact_destination(input.description, basic.typed)
		if destination_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
		if destination_error != .None {return {}, destination_error}
		options.size_bytes, options.signed = destination.size_bytes, destination.signed
		if op == .Negate && operand.mode == .Constant && destination.kind == .Uint {
			return retained_unary_error(input, report, node, operator, child, .Unsigned_Negation, false)
		}
	} else if op == .Complement && operand.mode == .Constant {
		return retained_unary_error(input, report, node, operator, child, .Untyped_Complement, false)
	}
	operand.provenance = {input.node, node.span}
	operand.symbol, operand.builtin = 0, 0
	if op == .Not {
		operand.type, error = retained_untyped_basic(data.artifact, .Bool)
		if error != .None {return {}, error}
	}
	if operand.mode != .Constant {
		operand.mode = .Value
		operand.exact = 0
		operand.nonconstant_origin = input.node if nonconstant else 0
		return operand, .None
	}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	capacity := 16
	for {
		output := make([]u8, capacity, input.scratch)
		if output == nil {return {}, .Allocation_Failed}
		folded, fold_error := exact_unary(op, value, options, output, input.scratch)
		if fold_error == .Too_Small {
			delete(output, input.scratch)
			if capacity > max(int) / 2 {return {}, .Too_Large}
			capacity *= 2
			continue
		}
		if fold_error == .Invalid_Value {
			delete(output, input.scratch)
			return retained_expr_uncovered(input, report)
		}
		if fold_error != .None {delete(output, input.scratch); return {}, fold_error}
		converted: [64]u8
		if basic.untyped == .Invalid && op != .Not {
			destination, _ := retained_exact_destination(input.description, basic.typed)
			checked, represent_error := exact_convert(folded, destination, converted[:], input.scratch)
			if represent_error == .Overflow || represent_error == .Truncates || represent_error == .Invalid_Value {
				delete(output, input.scratch)
				return retained_expr_uncovered(input, report)
			}
			if represent_error != .None {delete(output, input.scratch); return {}, represent_error}
			folded = checked
		}
		id, store_error := retained_store_exact(data, 0, folded)
		delete(output, input.scratch)
		if store_error != .None {return {}, store_error}
		operand.exact = id
		return operand, .None
	}
}
