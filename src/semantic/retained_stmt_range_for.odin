package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_stmt_range_for :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	op_node, op_node_error := syntax.node(input.tree, operator)
	if op_node_error != .None || op_node.kind != .Operator ||
	   u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {return .Invalid_Value}
	op_token, op_token_error := syntax.token(input.tree, op_node.tokens.start)
	if op_token_error != .None || op_token.kind != .Kw_For {return .Invalid_Value}
	iteration, iteration_error := syntax.next_sibling(input.tree, operator)
	if iteration_error != .None || iteration == 0 {return .Invalid_Value}
	iteration_node, iteration_node_error := syntax.node(input.tree, iteration)
	if iteration_node_error != .None {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_note_lexical_scope(input, scope, input.node); proof_error != .None {return proof_error}
	nested := input
	nested.scope, nested.expected_type = scope, 0
	if iteration_node.kind != .Iteration_Clause {
		nested.node = iteration
		if init_error := check_retained_statement(nested, report); init_error != .None {return init_error}
		separator, separator_error := syntax.next_sibling(input.tree, iteration)
		if separator_error != .None || separator == 0 {return .Invalid_Value}
		separator_node, separator_node_error := syntax.node(input.tree, separator)
		if separator_node_error != .None || separator_node.kind != .Operator ||
		   u64(separator_node.tokens.end) != u64(separator_node.tokens.start) + 1 {return .Invalid_Value}
		separator_token, token_error := syntax.token(input.tree, separator_node.tokens.start)
		if token_error != .None || separator_token.kind != .Semicolon {return .Invalid_Value}
		iteration, iteration_error = syntax.next_sibling(input.tree, separator)
		if iteration_error != .None || iteration == 0 {return .Invalid_Value}
		iteration_node, iteration_node_error = syntax.node(input.tree, iteration)
		if iteration_node_error != .None {return .Invalid_Value}
		if iteration_node.kind != .Iteration_Clause {return retained_uncovered_node(input, report)}
	}
	body, body_error := syntax.next_sibling(input.tree, iteration)
	if body_error != .None || body == 0 {return .Invalid_Value}
	body_node, body_node_error := syntax.node(input.tree, body)
	if body_node_error != .None {return .Invalid_Value}
	if body_node.kind != .Block_Statement && body_node.kind != .Do_Body {return retained_uncovered_node(input, report)}
	next, next_error := syntax.next_sibling(input.tree, body)
	if next_error != .None || next != 0 {return .Invalid_Value}
	bindings, bindings_error := syntax.first_child(input.tree, iteration)
	if bindings_error != .None || bindings == 0 {return .Invalid_Value}
	bindings_node, bindings_node_error := syntax.node(input.tree, bindings)
	if bindings_node_error != .None {return .Invalid_Value}
	if bindings_node.kind != .Expression_List {return retained_uncovered_node(input, report)}
	in_operator, in_error := syntax.next_sibling(input.tree, bindings)
	if in_error != .None || in_operator == 0 {return .Invalid_Value}
	in_node, in_node_error := syntax.node(input.tree, in_operator)
	if in_node_error != .None || in_node.kind != .Operator ||
	   u64(in_node.tokens.end) != u64(in_node.tokens.start) + 1 {return .Invalid_Value}
	in_token, in_token_error := syntax.token(input.tree, in_node.tokens.start)
	if in_token_error != .None || in_token.kind != .Kw_In {return .Invalid_Value}
	expression, expression_error := syntax.next_sibling(input.tree, in_operator)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None || next != 0 {return .Invalid_Value}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	names: [2]string
	spans: [2]source.Span
	addressable: [2]bool
	mutable: [2]bool
	count := 0
	duplicate := false
	for name, name_error := syntax.first_child(input.tree, bindings); name != 0; {
		if name_error != .None {return .Invalid_Value}
		if count == len(names) {return retained_uncovered_node(input, report)}
		node, node_error := syntax.node(input.tree, name)
		if node_error != .None {return .Invalid_Value}
		if node.kind == .Unary_Expression {
			address_operator, address_error := syntax.first_child(input.tree, name)
			if address_error != .None || address_operator == 0 {return .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, address_operator)
			if operator_node_error != .None || operator_node.kind != .Operator ||
			   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return .Invalid_Value}
			token, token_error := syntax.token(input.tree, operator_node.tokens.start)
			if token_error != .None {return .Invalid_Value}
			if token.kind != .And {return retained_uncovered_node(input, report)}
			identifier, identifier_error := syntax.next_sibling(input.tree, address_operator)
			if identifier_error != .None || identifier == 0 {return .Invalid_Value}
			extra, extra_error := syntax.next_sibling(input.tree, identifier)
			if extra_error != .None || extra != 0 {return .Invalid_Value}
			node, node_error = syntax.node(input.tree, identifier)
			if node_error != .None {return .Invalid_Value}
			addressable[count] = true
		}
		if node.kind != .Identifier_Expression || u64(node.tokens.end) != u64(node.tokens.start) + 1 {
			return retained_uncovered_node(input, report)
		}
		token, token_error := syntax.token(input.tree, node.tokens.start)
		if token_error != .None || token.span != node.span {return .Invalid_Value}
		if token.kind != .Identifier {return retained_uncovered_node(input, report)}
		if node.span.end < node.span.start || node.span.end > u64(len(view.text)) {return .Invalid_Value}
		names[count] = view.text[int(node.span.start):int(node.span.end)]
		spans[count] = node.span
		if names[count] == "" {return .Invalid_Value}
		if count > 0 && names[count] != "_" && names[count] == names[0] {
			duplicate = true
		}
		count += 1
		name, name_error = syntax.next_sibling(input.tree, name)
	}
	if count == 0 {return retained_uncovered_node(input, report)}
	nested.node = expression
	reverse, reverse_error := retained_statement_has_directive(input, "reverse")
	if reverse_error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
	if reverse_error != .None {return reverse_error}
	unwrapped, expression_node, unparen_error := retained_builtin_unparen(input.tree, expression)
	if unparen_error != .None {return unparen_error}
	element, index := Type_ID(0), Type_ID(0)
	membership_sensitive := false
	if expression_node.kind == .Range_Expression {
		if duplicate {return retained_uncovered_node(input, report)}
		nested.node = unwrapped
		checked, range_error := retained_check_range(nested, report, true, false)
		if range_error != .None {return range_error}
		if checked.lower.type == 0 {return retained_uncovered_node(input, report)}
		if reverse {
			if input.diagnostics == nil {return retained_uncovered_node(input, report)}
			node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return .Invalid_Value}
			finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span,
				message = "#reverse for is not supported with ranges, prefer an explicit for loop with init, condition, and post arguments"}
			if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return record_error}
			return retained_uncovered_node(input, report)
		}
		element = checked.lower.type
	} else {
		nested.node = expression
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return check_error}
		if (operand.mode != .Value && operand.mode != .Variable && operand.mode != .Constant && operand.mode != .Type) ||
		   operand.type == 0 {
			return retained_uncovered_node(nested, report)
		}
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return info_error}
		indirect := false
		if operand.mode != .Type && info.kind == .Pointer {
			if info.elem_a == 0 {return retained_uncovered_node(nested, report)}
			indirect = true
			base, base_error = retained_underlying_type(data.artifact, info.elem_a)
			if base_error != .None {return base_error}
			info, info_error = type_info(data.artifact, base)
			if info_error != .None {return info_error}
		}
		if duplicate && (operand.mode == .Type || info.kind != .Bit_Set) {
			return retained_uncovered_node(input, report)
		}
		message := ""
		if reverse && operand.mode == .Type && info.kind == .Enum {
			message = "#reverse for is not supported for enum types"
		} else if reverse && operand.mode != .Type && info.kind == .Map {
			message = "#reverse for is not supported for map types, as maps are unordered"
		}
		if message != "" {
			if input.diagnostics == nil {return retained_uncovered_node(input, report)}
			node, node_error := syntax.node(input.tree, input.node)
			if node_error != .None {return .Invalid_Value}
			finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span, message = message}
			if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return record_error}
			return retained_uncovered_node(input, report)
		}
		if operand.mode == .Type {
			path: [65]Type_ID
			if info.kind != .Enum ||
			   !retained_type_proven((^Artifact_Data)(data.artifact), operand.type, &path, 0) {
				return retained_uncovered_node(nested, report)
			}
			element = operand.type
		} else if info.kind == .Map {
			path: [65]Type_ID
			if operand.mode == .Constant || info.elem_a == 0 || info.elem_b == 0 ||
			   !retained_type_proven((^Artifact_Data)(data.artifact), operand.type, &path, 0) {
				return retained_uncovered_node(nested, report)
			}
			element, index = info.elem_a, info.elem_b
			membership_sensitive = true
			mutable[1] = true
		} else if info.kind == .Enumerated_Array {
			path: [65]Type_ID
			if operand.mode == .Constant || info.elem_a == 0 || info.elem_b == 0 ||
			   !retained_type_proven((^Artifact_Data)(data.artifact), operand.type, &path, 0) {
				return retained_uncovered_node(nested, report)
			}
			element, index = info.elem_a, info.elem_b
			mutable[0] = indirect || operand.mode == .Variable
		} else if info.kind == .Bit_Set {
			path: [65]Type_ID
			if info.elem_a == 0 ||
			   !retained_type_proven((^Artifact_Data)(data.artifact), operand.type, &path, 0) {
				return retained_uncovered_node(nested, report)
			}
			if count > 1 {
				if addressable[1] {return retained_uncovered_node(input, report)}
				if input.diagnostics == nil {return retained_uncovered_node(input, report)}
				finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = spans[1],
					message = "Expected a maximum of 1 identifier, got 2"}
				if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return error}
				count = 1
			}
			element = info.elem_a
			membership_sensitive = true
		} else if info.kind == .Array || info.kind == .Slice || info.kind == .Dynamic_Array || info.kind == .Fixed_Dynamic_Array {
			if operand.mode == .Constant || info.elem_a == 0 {return retained_uncovered_node(nested, report)}
			element = info.elem_a
			mutable[0] = info.kind == .Slice || info.kind == .Dynamic_Array || indirect || operand.mode == .Variable
		} else {
			basic, basic_error := retained_basic_info(data.artifact, base)
			if basic_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
			if basic_error != .None {return basic_error}
			if basic.typed != .String && basic.typed != .String16 && basic.untyped != .String {
				return retained_uncovered_node(nested, report)
			}
			element, basic_error = retained_typed_basic(data.artifact, .Rune)
			if basic_error != .None {return basic_error}
		}
	}
	for i in 0..<count {
		if addressable[i] && !mutable[i] {return retained_uncovered_node(input, report)}
	}
	if index == 0 {
		index_error: Error
		index, index_error = retained_typed_basic(data.artifact, .Int)
		if index_error != .None {return index_error}
	}
	if data.program_obligations_enabled && membership_sensitive && count == 1 && !addressable[0] && names[0] != "_" {
		outer, lookup_error := lookup_name(data.artifact, scope, names[0])
		if lookup_error != .None && lookup_error != .Unresolved {return lookup_error}
		if lookup_error == .None {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return artifact_error}
			if outer == 0 || u64(outer) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
			existing := artifact.symbols[int(outer) - 1].type
			equal := existing == 0
			if existing != 0 {
				equal_error: Error
				equal, equal_error = types_equal(data.artifact, existing, element)
				if equal_error != .None {return equal_error}
			}
			if equal {
				if obligation_error := retained_program_record_obligation(input.checker, "Loop_Membership_Shadow", spans[0], .Identifier_Expression); obligation_error != .None {
					return obligation_error
				}
			}
		}
	}
	types := [2]Type_ID{element, index}
	for i in 0..<count {
		if names[i] == "_" {continue}
		symbol, symbol_error := artifact_symbol(data.artifact, names[i], scope, .Variable, types[i], false, spans[i])
		if symbol_error != .None {return symbol_error}
		mode := Addressing_Mode.Variable if addressable[i] else .Value
		if register_error := retained_register_lexical_operand(input.checker, symbol, mode); register_error != .None {
			return register_error
		}
	}
	nested.node = body
	return retained_check_control_body(nested, report)
}
