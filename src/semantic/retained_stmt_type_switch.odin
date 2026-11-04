package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package")
Retained_Type_Switch_Variant :: struct {
	type: Type_ID,
	seen: bool,
}

@(private="package")
Retained_Type_Switch_Case :: struct {
	clause: syntax.Node_ID,
	binding_type: Type_ID,
}

@(private="package")
retained_stmt_type_switch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	partial, partial_error := retained_statement_has_directive(input, "partial")
	if partial_error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
	if partial_error != .None {return partial_error}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	op_node, op_error := syntax.node(input.tree, operator)
	if op_error != .None || op_node.kind != .Operator || u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {
		return .Invalid_Value
	}
	op_token, token_error := syntax.token(input.tree, op_node.tokens.start)
	if token_error != .None || op_token.kind != .Kw_Switch {return .Invalid_Value}
	header, header_error := syntax.next_sibling(input.tree, operator)
	if header_error != .None || header == 0 {return .Invalid_Value}
	header_node, header_node_error := syntax.node(input.tree, header)
	if header_node_error != .None || header_node.kind != .Type_Switch_Clause {return .Invalid_Value}
	body, body_error := syntax.next_sibling(input.tree, header)
	if body_error != .None || body == 0 {return .Invalid_Value}
	body_node, body_node_error := syntax.node(input.tree, body)
	extra, extra_error := syntax.next_sibling(input.tree, body)
	if body_node_error != .None || body_node.kind != .Switch_Body || extra_error != .None || extra != 0 {
		return .Invalid_Value
	}
	bindings, bindings_error := syntax.first_child(input.tree, header)
	if bindings_error != .None || bindings == 0 {return .Invalid_Value}
	bindings_node, bindings_node_error := syntax.node(input.tree, bindings)
	if bindings_node_error != .None || bindings_node.kind != .Expression_List {
		return retained_uncovered_node(input, report)
	}
	binding, binding_error := syntax.first_child(input.tree, bindings)
	if binding_error != .None || binding == 0 {return .Invalid_Value}
	binding_node, binding_node_error := syntax.node(input.tree, binding)
	next, next_error := syntax.next_sibling(input.tree, binding)
	if binding_node_error != .None || next_error != .None {return .Invalid_Value}
	addressable := false
	if binding_node.kind == .Unary_Expression {
		address_operator, address_error := syntax.first_child(input.tree, binding)
		if address_error != .None || address_operator == 0 {return .Invalid_Value}
		address_node, address_node_error := syntax.node(input.tree, address_operator)
		if address_node_error != .None || address_node.kind != .Operator ||
		   u64(address_node.tokens.end) != u64(address_node.tokens.start) + 1 {return .Invalid_Value}
		address_token, address_token_error := syntax.token(input.tree, address_node.tokens.start)
		if address_token_error != .None || address_token.kind != .And {return retained_uncovered_node(input, report)}
		binding, binding_error = syntax.next_sibling(input.tree, address_operator)
		if binding_error != .None || binding == 0 {return .Invalid_Value}
		binding_node, binding_node_error = syntax.node(input.tree, binding)
		child_next, child_next_error := syntax.next_sibling(input.tree, binding)
		if binding_node_error != .None || child_next_error != .None || child_next != 0 {return .Invalid_Value}
		addressable = true
	}
	if binding_node.kind != .Identifier_Expression || next != 0 ||
	   u64(binding_node.tokens.end) != u64(binding_node.tokens.start) + 1 {
		return retained_uncovered_node(input, report)
	}
	binding_token, binding_token_error := syntax.token(input.tree, binding_node.tokens.start)
	if binding_token_error != .None || binding_token.kind != .Identifier || binding_token.span != binding_node.span {
		return .Invalid_Value
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || binding_node.span.end < binding_node.span.start ||
	   binding_node.span.end > u64(len(view.text)) {return .Invalid_Value}
	name := view.text[int(binding_node.span.start):int(binding_node.span.end)]
	if name == "" {return .Invalid_Value}
	in_operator, in_error := syntax.next_sibling(input.tree, bindings)
	if in_error != .None || in_operator == 0 {return .Invalid_Value}
	in_node, in_node_error := syntax.node(input.tree, in_operator)
	if in_node_error != .None || in_node.kind != .Operator ||
	   u64(in_node.tokens.end) != u64(in_node.tokens.start) + 1 {return .Invalid_Value}
	in_token, in_token_error := syntax.token(input.tree, in_node.tokens.start)
	if in_token_error != .None || in_token.kind != .Kw_In {return .Invalid_Value}
	tag, tag_error := syntax.next_sibling(input.tree, in_operator)
	if tag_error != .None || tag == 0 {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, tag)
	if next_error != .None || next != 0 {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_note_lexical_scope(input, scope, input.node); proof_error != .None {return proof_error}
	nested := input
	nested.scope, nested.node, nested.expected_type = scope, tag, 0
	operand, operand_error := check_retained_expression(nested, report)
	if operand_error != .None {return operand_error}
	if operand.mode != .Value && operand.mode != .Variable {return retained_uncovered_node(nested, report)}
	value_type := operand.type
	base, base_error := retained_underlying_type(data.artifact, value_type)
	if base_error != .None {return base_error}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	info := artifact.types[int(base) - 1]
	pointer_tag := info.kind == .Pointer
	if pointer_tag {
		value_type = info.elem_a
		base, base_error = retained_underlying_type(data.artifact, value_type)
		if base_error != .None {return base_error}
		info = artifact.types[int(base) - 1]
	}
	any_tag := info.kind == .Any || info.kind == .Basic && info.basic.typed == .Any
	if any_tag && partial {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		statement, statement_error := syntax.node(input.tree, input.node)
		if statement_error != .None {return .Invalid_Value}
		if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM021", severity = .Error, primary = statement.span,
			message = "#partial switch statement may only be used with a union",
		}); record_error != .None {return record_error}
	}
	if !any_tag && (info.kind != .Union || !info.retained_union || info.retained_union_invalid_nil) {
		return retained_uncovered_node(nested, report)
	}
	variants := make([dynamic]Retained_Type_Switch_Variant, 0, 0, input.scratch)
	defer delete(variants)
	if !any_tag {
		for symbol in artifact.symbols {
			if symbol.scope != info.members {continue}
			if symbol.kind != .Variable || member_name(artifact, symbol) != "" {return .Invalid_Value}
			if len(variants) == max(int) {return .Too_Large}
			if reserve(&variants, len(variants) + 1) != nil {return .Allocation_Failed}
			append(&variants, Retained_Type_Switch_Variant{type = symbol.type})
		}
	}
	cases := make([dynamic]Retained_Type_Switch_Case, 0, 0, input.scratch)
	defer delete(cases)
	findings := make([dynamic]struct {clause, value, previous_nil: syntax.Node_ID, unknown: Type_ID}, 0, 0, input.scratch)
	defer delete(findings)
	have_default := false
	first_nil := syntax.Node_ID(0)
	for clause, clause_error := syntax.first_child(input.tree, body); clause != 0; {
		if clause_error != .None {return .Invalid_Value}
		values, _, roles_error := retained_stmt_switch_clause(input.tree, clause)
		if roles_error != .None {return roles_error}
		binding_type := value_type
		if values == 0 {
			if have_default {return retained_uncovered_node(input, report)}
			have_default = true
		} else {
			first, first_error := syntax.first_child(input.tree, values)
			if first_error != .None || first == 0 {return .Invalid_Value}
			count := 0
			for value, value_error := first, syntax.Error.None; value != 0; {
				if value_error != .None {return .Invalid_Value}
				nested.node, nested.expected_type = value, 0
				case_operand, case_error := check_retained_expression(nested, report)
				if case_error != .None {return case_error}
				if case_operand.mode != .Type {
					if case_operand.mode != .Value {return retained_uncovered_node(nested, report)}
					basic, basic_error := retained_basic_info(data.artifact, case_operand.type)
					if basic_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
					if basic_error != .None {return basic_error}
					if basic.untyped != .Nil || !any_tag && info.retained_union_nil == .No_Nil {
						return retained_uncovered_node(nested, report)
					}
					if first_nil == 0 {
						first_nil = value
					} else {
						if len(findings) == max(int) {return .Too_Large}
						if reserve(&findings, len(findings) + 1) != nil {return .Allocation_Failed}
						append(&findings, {clause = clause, value = value, previous_nil = first_nil})
					}
					count += 1
					binding_type = value_type
					value, value_error = syntax.next_sibling(input.tree, value)
					continue
				}
				match := -1
				for variant, index in variants {
					equal, equal_error := types_equal(data.artifact, case_operand.type, variant.type)
					if equal_error != .None {return equal_error}
					if equal {match = index; break}
				}
				if any_tag && match < 0 {
					if len(variants) == max(int) {return .Too_Large}
					if reserve(&variants, len(variants) + 1) != nil {return .Allocation_Failed}
					match = len(variants)
					append(&variants, Retained_Type_Switch_Variant{type = case_operand.type})
				}
				if match < 0 || variants[match].seen {
					if len(findings) == max(int) {return .Too_Large}
					if reserve(&findings, len(findings) + 1) != nil {return .Allocation_Failed}
					unknown := case_operand.type if match < 0 else Type_ID(0)
					append(&findings, {clause = clause, value = value, unknown = unknown})
				} else {
					variants[match].seen = true
				}
				count += 1
				if count == 1 && match >= 0 {binding_type = case_operand.type} else {binding_type = value_type}
				value, value_error = syntax.next_sibling(input.tree, value)
			}
		}
		if len(cases) == max(int) {return .Too_Large}
		if reserve(&cases, len(cases) + 1) != nil {return .Allocation_Failed}
		append(&cases, Retained_Type_Switch_Case{clause, binding_type})
		clause, clause_error = syntax.next_sibling(input.tree, clause)
	}
	if !partial && !any_tag {
		missing := 0
		for variant in variants {
			if !variant.seen {missing += 1}
		}
		if missing != 0 {
			if missing_error := retained_type_switch_missing(input, report, variants[:], missing); missing_error != .None {
				return missing_error
			}
		}
	}
	if addressable && !pointer_tag && !any_tag {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		prefix, suffix := "The element variable '", "' cannot be made addressable"
		if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
		message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
		if message == nil {return .Allocation_Failed}
		at := copy(message, prefix)
		at += copy(message[at:], name)
		at += copy(message[at:], suffix)
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM021", severity = .Error,
			primary = {binding_node.span.file, binding_node.span.start, binding_node.span.start},
			message = string(message[:at]),
		})
		delete(message, input.scratch)
		if record_error != .None {return record_error}
	}
	for finding in findings {
		if finding.previous_nil != 0 {
			if input.diagnostics == nil {return retained_uncovered_node(input, report)}
			node, node_error := syntax.node(input.tree, finding.value)
			previous, previous_error := syntax.node(input.tree, finding.previous_nil)
			if node_error != .None || previous_error != .None {return .Invalid_Value}
			labels := [1]diagnostic.Label{{previous.span, " 'nil' was already previously seen"}}
			if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM021", severity = .Error, primary = node.span,
				message = "'nil' case has already been handled previously", labels = labels[:],
			}); record_error != .None {return record_error}
		} else if finding.unknown != 0 {
			if unknown_error := retained_type_switch_unknown(input, report, finding.value, finding.unknown); unknown_error != .None {
				return unknown_error
			}
		} else {
			if duplicate_error := retained_type_switch_duplicate(input, report, finding.clause, finding.value); duplicate_error != .None {
				return duplicate_error
			}
		}
	}
	for entry in cases {
		_, statements, roles_error := retained_stmt_switch_clause(input.tree, entry.clause)
		if roles_error != .None {return roles_error}
		if statements == 0 {continue}
		case_scope, case_scope_error := artifact_scope(data.artifact, scope, .Block)
		if case_scope_error != .None {return case_scope_error}
		if name != "_" {
			symbol, symbol_error := artifact_symbol(data.artifact, name, case_scope, .Variable, entry.binding_type, false, binding_node.span)
			if symbol_error != .None {return symbol_error}
			mode := Addressing_Mode.Variable if addressable else Addressing_Mode.Value
			if register_error := retained_register_lexical_operand(input.checker, symbol, mode); register_error != .None {
				return register_error
			}
		}
		if proof_error := retained_body_prepare_lexical_scope(input, case_scope, statements, report); proof_error != .None {
			return proof_error
		}
		case_input := nested
		case_input.scope, case_input.node, case_input.expected_type = case_scope, statements, 0
		first, first_error := syntax.first_child(input.tree, statements)
		if first_error != .None {return .Invalid_Value}
		count := 0
		for current := first; current != 0; {
			statement, statement_error := syntax.node(input.tree, current)
			if statement_error != .None {return .Invalid_Value}
			constant, constant_error := retained_body_constant_statement(case_input, current)
			if constant_error != .None {return constant_error}
			if statement.kind != .Empty_Statement && !constant {count += 1}
			current, statement_error = syntax.next_sibling(input.tree, current)
			if statement_error != .None {return .Invalid_Value}
		}
		if check_error := retained_check_statement_sequence(case_input, report, first, count); check_error != .None {
			return check_error
		}
	}
	return .None
}

@(private="package")
retained_type_switch_case_root :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, value: syntax.Node_ID) -> (syntax.Node_ID, Error) {
	node, node_error := syntax.node(input.tree, value)
	if node_error != .None {return 0, .Invalid_Value}
	if node.kind == .Call_Expression {
		callee, callee_error := syntax.first_child(input.tree, value)
		if callee_error != .None || callee == 0 {return 0, .Invalid_Value}
		nested := input
		nested.node, nested.diagnostics, nested.retention_owner = callee, nil, 0
		callee_value, check_error := check_retained_expression(nested, report)
		if check_error != .None {return 0, check_error}
		if callee_value.mode == .Generic_Record {return callee, .None}
		if callee_value.mode != .Builtin {return 0, retained_uncovered_node(input, report)}
	}
	return value, .None
}

@(private="package")
retained_type_switch_unknown :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, value: syntax.Node_ID, type: Type_ID) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	spelling, spelling_error := retained_type_switch_scalar_pointer_text(input, type)
	if spelling_error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
	if spelling_error != .None {return spelling_error}
	defer delete(spelling, input.scratch)
	root, root_error := retained_type_switch_case_root(input, report, value)
	if root_error != .None {return root_error}
	node, node_error := syntax.node(input.tree, root)
	if node_error != .None {return .Invalid_Value}
	prefix := "Unknown variant type, got '"
	if len(spelling) > max(int) - len(prefix) - 1 {return .Too_Large}
	message := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM021", severity = .Error, primary = node.span, message = string(message[:at]),
	})
}

@(private="package", require_results)
retained_type_switch_scalar_pointer_text :: proc(input: Retained_Check_Input, type: Type_ID) -> (string, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return "", artifact_error}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	current := type
	depth := 0
	for depth <= len(artifact.types) {
		canonical, canonical_error := type_identity(checker.artifact, current)
		if canonical_error != .None {return "", canonical_error}
		info, info_error := type_info(checker.artifact, canonical)
		if info_error != .None {return "", info_error}
		if info.kind == .Pointer {
			current = info.elem_a
			depth += 1
			continue
		}
		spelling := ""
		nominal := ""
		defer if nominal != "" {delete(nominal, input.scratch)}
		instance, instance_error := retained_generic_instance_state(checker.artifact, canonical)
		if instance_error == .None {
			if instance != .Complete {return "", .Uncovered_Construct}
			generic, rendered := render_member_type(checker.artifact, canonical, input.description, mem.dynamic_arena_allocator(&arena))
			if !rendered {return "", .Uncovered_Construct}
			spelling = generic
		} else {
			if instance_error != .Unresolved {return "", instance_error}
			basic, basic_error := retained_underlying_basic(checker.artifact, canonical)
			if basic_error == .Invalid_Kind {return "", .Uncovered_Construct}
			if basic_error != .None {return "", basic_error}
			spelling = retained_basic_spelling(basic)
			if basic.untyped != .Invalid || spelling == "" {return "", .Uncovered_Construct}
			if info.kind == .Distinct {
				found, nominal_ok: bool
				nominal, found, nominal_ok = render_member_nominal_select(checker.artifact, canonical, input.scratch, true)
				if !nominal_ok || !found {return "", .Uncovered_Construct}
				spelling = nominal
			} else if info.kind != .Basic {
				return "", .Uncovered_Construct
			}
		}
		if depth > max(int) - len(spelling) {return "", .Too_Large}
		buffer := make([]u8, depth + len(spelling), input.scratch)
		if buffer == nil {return "", .Allocation_Failed}
		for i in 0..<depth {buffer[i] = '^'}
		copy(buffer[depth:], spelling)
		return string(buffer), .None
	}
	return "", .Uncovered_Construct
}

@(private="package")
retained_type_switch_missing :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, variants: []Retained_Type_Switch_Variant, missing: int) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	statement, statement_error := syntax.node(input.tree, input.node)
	if statement_error != .None || missing <= 0 {return .Invalid_Value}
	spellings := make([]string, missing, input.scratch)
	if spellings == nil {return .Allocation_Failed}
	defer {
		for spelling in spellings {if spelling != "" {delete(spelling, input.scratch)}}
		delete(spellings, input.scratch)
	}
	count, size := 0, len("Unhandled switch case: ")
	for variant in variants {
		if variant.seen {continue}
		spelling, spelling_error := retained_type_switch_scalar_pointer_text(input, variant.type)
		if spelling_error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
		if spelling_error != .None {return spelling_error}
		if count >= missing {
			delete(spelling, input.scratch)
			return .Invalid_Value
		}
		spellings[count] = spelling
		if len(spelling) > max(int) - size - 1 {return .Too_Large}
		count += 1
		size += len(spelling) + 1
	}
	if count != missing {return .Invalid_Value}
	text := make([]u8, size, input.scratch)
	if text == nil {return .Allocation_Failed}
	defer delete(text, input.scratch)
	point := source.Span{statement.span.file, statement.span.start, statement.span.start}
	if missing == 1 {
		at := copy(text, "Unhandled switch case: ")
		at += copy(text[at:], spellings[0])
		notes := [1]string{"\tSuggestion: Was '#partial switch' wanted?"}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM021", severity = .Error, primary = point, message = string(text[:at]), notes = notes[:],
		})
	}
	notes := make([]string, missing, input.scratch)
	if notes == nil {return .Allocation_Failed}
	defer delete(notes, input.scratch)
	at := 0
	for spelling, index in spellings {
		start := at
		at += copy(text[at:], "\t")
		at += copy(text[at:], spelling)
		notes[index] = string(text[start:at])
	}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM021", severity = .Error, primary = point, message = "Unhandled switch cases:", notes = notes,
	})
}

@(private="package")
retained_type_switch_duplicate :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, clause, value: syntax.Node_ID) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	root, root_error := retained_type_switch_case_root(input, report, value)
	if root_error != .None {return root_error}
	node, node_error := syntax.node(input.tree, root)
	if node_error != .None || node.span.end < node.span.start ||
	   node.span.end - node.span.start > u64(max(int) - len("Duplicate type case ''")) {return .Invalid_Value}
	buffer := make([]u8, max(1, int(node.span.end - node.span.start)), input.scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, root, buffer)
	if spelling_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
	if spelling_error != .None {return spelling_error}
	message := make([]u8, len(spelling) + len("Duplicate type case ''"), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Duplicate type case '")
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	operator, operator_error := syntax.first_child(input.tree, clause)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator {return .Invalid_Value}
	labels := [1]diagnostic.Label{{operator_node.span, "previous type case"}}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM021", severity = .Error, primary = node.span,
		message = string(message[:at]), labels = labels[:],
	})
}
