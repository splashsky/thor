package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
Retained_Switch_Seen_Case :: struct {
	value: Exact_ID,
	span: source.Span,
}

@(private="package")
Retained_Switch_Seen_Type :: struct {
	type: Type_ID,
	span: source.Span,
}

@(private="package")
retained_stmt_switch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	partial, partial_error := retained_statement_has_directive(input, "partial")
	if partial_error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
	if partial_error != .None {return partial_error}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	operator, operator_error := syntax.first_child(input.tree, input.node)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	op_node, op_node_error := syntax.node(input.tree, operator)
	if op_node_error != .None || op_node.kind != .Operator ||
	   u64(op_node.tokens.end) != u64(op_node.tokens.start) + 1 {return .Invalid_Value}
	op_token, token_error := syntax.token(input.tree, op_node.tokens.start)
	if token_error != .None || op_token.kind != .Kw_Switch {return .Invalid_Value}
	part, part_error := syntax.next_sibling(input.tree, operator)
	if part_error != .None || part == 0 {return .Invalid_Value}
	part_node, part_node_error := syntax.node(input.tree, part)
	if part_node_error != .None {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return scope_error}
	if proof_error := retained_body_note_lexical_scope(input, scope, input.node); proof_error != .None {return proof_error}
	nested := input
	nested.scope, nested.expected_type = scope, 0
	if part_node.kind != .Switch_Value && part_node.kind != .Switch_Body {
		nested.node = part
		if init_error := check_retained_statement(nested, report); init_error != .None {return init_error}
		separator, separator_error := syntax.next_sibling(input.tree, part)
		if separator_error != .None || separator == 0 {return .Invalid_Value}
		separator_node, separator_node_error := syntax.node(input.tree, separator)
		if separator_node_error != .None || separator_node.kind != .Operator ||
		   u64(separator_node.tokens.end) != u64(separator_node.tokens.start) + 1 {return .Invalid_Value}
		separator_token, separator_token_error := syntax.token(input.tree, separator_node.tokens.start)
		if separator_token_error != .None || separator_token.kind != .Semicolon {return .Invalid_Value}
		part, part_error = syntax.next_sibling(input.tree, separator)
		if part_error != .None || part == 0 {return .Invalid_Value}
		part_node, part_node_error = syntax.node(input.tree, part)
		if part_node_error != .None {return .Invalid_Value}
	}
	tag_type, type_error := retained_typed_basic(data.artifact, .Bool)
	if type_error != .None {return type_error}
	enum_type := Type_ID(0)
	typeid_tag := false
	if part_node.kind == .Switch_Value {
		tag, tag_error := syntax.first_child(input.tree, part)
		if tag_error != .None || tag == 0 {return .Invalid_Value}
		extra, extra_error := syntax.next_sibling(input.tree, tag)
		if extra_error != .None || extra != 0 {return .Invalid_Value}
		nested.node = tag
		operand, operand_error := check_retained_expression(nested, report)
		if operand_error != .None {return operand_error}
		if operand.mode != .Constant && operand.mode != .Value && operand.mode != .Variable {
			return retained_uncovered_node(nested, report)
		}
		assignment := nested
		assignment.diagnostics = nil
		converted, conversion_error := retained_check_assignment(assignment, operand, 0, "switch expression", false, report)
		if conversion_error != .None {return conversion_error}
		tag_type = converted.type
		is_enum, enum_error := retained_complete_enum_operand(data.artifact, converted)
		if enum_error != .None {return enum_error}
		if is_enum {
			path: [65]Type_ID
			if !retained_type_proven((^Artifact_Data)(data.artifact), tag_type, &path, 0) {
				return retained_uncovered_node(nested, report)
			}
			enum_type, enum_error = retained_underlying_type(data.artifact, tag_type)
			if enum_error != .None {return enum_error}
		} else {
			class, class_error := retained_value_class(data.artifact, tag_type)
			if class_error == .Invalid_Kind {
				basic, basic_error := retained_underlying_basic(data.artifact, tag_type)
				if basic_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
				if basic_error != .None {return basic_error}
				typeid_tag = basic.typed == .Typeid
				if !typeid_tag {return retained_uncovered_node(nested, report)}
			} else {
				if class_error != .None {return class_error}
				if class != .Bool && class != .Integer && class != .Float && class != .String {
					return retained_uncovered_node(nested, report)
				}
				if class == .String {
					basic, basic_error := retained_underlying_basic(data.artifact, tag_type)
					if basic_error != .None {return basic_error}
					if basic.typed != .String {return retained_uncovered_node(nested, report)}
				}
			}
		}
		if partial && !is_enum {
			if input.diagnostics == nil {return retained_uncovered_node(nested, report)}
			tag_node, tag_node_error := syntax.node(input.tree, tag)
			if tag_node_error != .None {return .Invalid_Value}
			if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
				code = "SEM010", severity = .Error, primary = tag_node.span,
				message = "#partial switch statement can be only used with an enum type",
			}); record_error != .None {return record_error}
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None || part == 0 {return .Invalid_Value}
		part_node, part_node_error = syntax.node(input.tree, part)
		if part_node_error != .None {return .Invalid_Value}
	} else if partial {
		if part_node.kind != .Switch_Body || input.diagnostics == nil {return retained_uncovered_node(input, report)}
		brace, brace_error := syntax.token(input.tree, part_node.tokens.start)
		view, view_error := source.view(input.snapshot)
		if brace_error != .None || brace.kind != .Open_Brace || view_error != .None ||
		   brace.span.file != view.file || brace.span.start > u64(len(view.text)) ||
		   u64(len(view.text)) - brace.span.start < 4 {
			return retained_uncovered_node(input, report)
		}
		for i in int(brace.span.start)..<int(brace.span.start + 4) {
			if view.text[i] >= 128 || view.text[i] == '\r' || view.text[i] == '\n' {
				return retained_uncovered_node(input, report)
			}
		}
		if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = {brace.span.file, brace.span.start, brace.span.start + 4},
			message = "#partial switch statement can be only used with an enum type",
		}); record_error != .None {return record_error}
	}
	if part_node.kind != .Switch_Body {return .Invalid_Value}
	extra, extra_error := syntax.next_sibling(input.tree, part)
	if extra_error != .None || extra != 0 {return .Invalid_Value}
	body := part
	values := make([dynamic]Retained_Switch_Seen_Case, 0, 0, input.scratch)
	defer delete(values)
	type_values := make([dynamic]Retained_Switch_Seen_Type, 0, 0, input.scratch)
	defer delete(type_values)
	enum_cases := make([dynamic]Symbol_ID, 0, 0, input.scratch)
	defer delete(enum_cases)
	have_default := false
	first_default: source.Span
	for clause, clause_error := syntax.first_child(input.tree, body); clause != 0; {
		if clause_error != .None {return .Invalid_Value}
		cases, statements, roles_error := retained_stmt_switch_clause(input.tree, clause)
		if roles_error != .None {return roles_error}
		if cases == 0 {
			case_operator, case_operator_error := syntax.first_child(input.tree, clause)
			if case_operator_error != .None || case_operator == 0 {return .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, case_operator)
			if operator_node_error != .None {return .Invalid_Value}
			if have_default {
				if input.diagnostics == nil {return retained_uncovered_node(input, report)}
				span := operator_node.span
				if statements != 0 {
					clause_node, clause_node_error := syntax.node(input.tree, clause)
					if clause_node_error != .None {return .Invalid_Value}
					span = clause_node.span
				}
				labels := [1]diagnostic.Label{{first_default, "first"}}
				if record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM021", severity = .Error, primary = span,
					message = "multiple default clauses", labels = labels[:],
				}); record_error != .None {return record_error}
			} else {
				have_default, first_default = true, operator_node.span
			}
		} else {
			first, first_error := syntax.first_child(input.tree, cases)
			if first_error != .None || first == 0 {return .Invalid_Value}
			for value, value_error := first, syntax.Error.None; value != 0; {
				if value_error != .None {return .Invalid_Value}
				nested.node, nested.expected_type = value, tag_type
				operand: Retained_Operand
				operand_error: Error
				if typeid_tag {
					operand, operand_error = retained_builtin_expression_or_type(nested, report, value)
				} else {
					operand, operand_error = check_retained_expression(nested, report)
				}
				if operand_error != .None {return operand_error}
				if typeid_tag && operand.mode == .Type {
					if input.options.no_rtti || operand.type == 0 {return retained_uncovered_node(nested, report)}
					type, default_error := retained_default_type(data.artifact, operand.type)
					if default_error != .None {return default_error}
					path: [65]Type_ID
					if !retained_type_proven((^Artifact_Data)(data.artifact), type, &path, 0) {
						return retained_uncovered_node(nested, report)
					}
					shown, shown_node, shown_error := retained_builtin_unparen(input.tree, value)
					if shown_error != .None {return shown_error}
					duplicate := false
					for previous in type_values {
						equal, equal_error := types_equal(data.artifact, type, previous.type)
						if equal_error != .None {return equal_error}
						if equal {
							if duplicate_error := retained_switch_duplicate(input, report, shown, shown_node, previous.span); duplicate_error != .None {
								return duplicate_error
							}
							duplicate = true
							break
						}
					}
					if !duplicate {
						if len(type_values) == max(int) {return .Too_Large}
						if reserve(&type_values, len(type_values) + 1) != nil {return .Allocation_Failed}
						append(&type_values, Retained_Switch_Seen_Type{type, shown_node.span})
					}
					if input.retention_owner != 0 {
						if dependency_error := artifact_record_retention_dependency(data.artifact, {
							owner = input.retention_owner, type = type, reason = .Type_Info, span = shown_node.span,
						}); dependency_error != .None {return dependency_error}
					}
					value, value_error = syntax.next_sibling(input.tree, value)
					continue
				}
				if operand.mode != .Constant && operand.mode != .Value && operand.mode != .Variable {
					return retained_uncovered_node(nested, report)
				}
				assignment := nested
				assignment.diagnostics = nil
				converted, conversion_error := retained_check_assignment(assignment, operand, tag_type, "switch case", false, report)
				if conversion_error != .None {return conversion_error}
				if converted.mode == .Constant {
					if converted.exact == 0 || u64(converted.exact) > u64(len(data.values)) {return .Invalid_Value}
					shown, shown_node, shown_error := retained_builtin_unparen(input.tree, value)
					if shown_error != .None {return shown_error}
					duplicate := false
					for previous in values {
						equal, equal_error := exact_compare(.Equal, data.values[int(previous.value) - 1].value,
						                                    data.values[int(converted.exact) - 1].value, input.scratch)
						if equal_error == .Invalid_Value || equal_error == .Invalid_Kind {
							return retained_uncovered_node(nested, report)
						}
						if equal_error != .None {return equal_error}
						if equal {
							if duplicate_error := retained_switch_duplicate(input, report, shown, shown_node, previous.span); duplicate_error != .None {
								return duplicate_error
							}
							duplicate = true
							break
						}
					}
					if !duplicate {
						if len(values) == max(int) {return .Too_Large}
						if reserve(&values, len(values) + 1) != nil {return .Allocation_Failed}
						append(&values, Retained_Switch_Seen_Case{converted.exact, shown_node.span})
					}
					if enum_type != 0 && !partial && converted.symbol != 0 {
						if len(enum_cases) == max(int) {return .Too_Large}
						if reserve(&enum_cases, len(enum_cases) + 1) != nil {return .Allocation_Failed}
						append(&enum_cases, converted.symbol)
					}
				}
				value, value_error = syntax.next_sibling(input.tree, value)
			}
		}
		clause, clause_error = syntax.next_sibling(input.tree, clause)
	}
	if enum_type != 0 && !partial {
		missing, missing_error := retained_switch_missing_enum_cases(input, enum_type, values[:], enum_cases[:])
		if missing_error == .Uncovered_Construct {return retained_uncovered_node(input, report)}
		if missing_error != .None {return missing_error}
		defer delete(missing)
		if len(missing) != 0 {
			if record_error := retained_switch_report_missing_enum(input, report, missing[:]); record_error != .None {
				return record_error
			}
		}
	}
	for clause, clause_error := syntax.first_child(input.tree, body); clause != 0; {
		if clause_error != .None {return .Invalid_Value}
		_, statements, roles_error := retained_stmt_switch_clause(input.tree, clause)
		if roles_error != .None {return roles_error}
		if statements != 0 {
			case_scope, case_scope_error := artifact_scope(data.artifact, scope, .Block)
			if case_scope_error != .None {return case_scope_error}
			if proof_error := retained_body_prepare_lexical_scope(input, case_scope, statements, report); proof_error != .None {return proof_error}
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
		clause, clause_error = syntax.next_sibling(input.tree, clause)
	}
	return .None
}

@(private="package")
retained_switch_duplicate :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, shown: syntax.Node_ID, node: syntax.Node, previous: source.Span) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	if node.span.end < node.span.start || node.span.end - node.span.start > u64(max(int) - 18) {return .Invalid_Value}
	buffer := make([]u8, max(1, int(node.span.end - node.span.start)), input.scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, shown, buffer)
	if spelling_error == .Invalid_Kind {return retained_uncovered_node(input, report)}
	if spelling_error != .None {return spelling_error}
	message := make([]u8, len(spelling) + len("Duplicate case ''"), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Duplicate case '")
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	labels := [1]diagnostic.Label{{previous, "previous case"}}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM021", severity = .Error, primary = node.span,
		message = string(message[:at]), labels = labels[:],
	})
}

@(private="package")
retained_switch_report_missing_enum :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, missing: []Symbol_ID) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return artifact_error}
	statement, statement_error := syntax.node(input.tree, input.node)
	if statement_error != .None || len(missing) == 0 {return .Invalid_Value}
	size := len("Unhandled switch case: ") + len("\tSuggestion: Was '#partial switch' wanted?")
	for symbol in missing {
		if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
		name := artifact.symbols[int(symbol) - 1]
		if int(name.name_len) > max(int) - size - 1 {return .Too_Large}
		size += int(name.name_len) + 1
	}
	text := make([]u8, size, input.scratch)
	if text == nil {return .Allocation_Failed}
	defer delete(text, input.scratch)
	if len(missing) == 1 {
		name := artifact.symbols[int(missing[0]) - 1]
		at := copy(text, "Unhandled switch case: ")
		at += copy(text[at:], pool_text(artifact, name.name_off, name.name_len))
		at += copy(text[at:], "\tSuggestion: Was '#partial switch' wanted?")
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM_SINGLE_ENUM_SWITCH", severity = .Error,
			primary = {statement.span.file, statement.span.start, statement.span.start},
			message = string(text[:at]),
		})
	}
	notes := make([]string, len(missing) + 1, input.scratch)
	if notes == nil {return .Allocation_Failed}
	defer delete(notes, input.scratch)
	at := 0
	for symbol, index in missing {
		name := artifact.symbols[int(symbol) - 1]
		start := at
		at += copy(text[at:], "\t")
		at += copy(text[at:], pool_text(artifact, name.name_off, name.name_len))
		notes[index] = string(text[start:at])
	}
	notes[len(missing)] = "\tSuggestion: Was '#partial switch' wanted?"
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM021", severity = .Error, primary = statement.span,
		message = "Unhandled switch cases:", notes = notes,
	})
}

@(private="package", require_results)
retained_switch_missing_enum_cases :: proc(input: Retained_Check_Input, enum_type: Type_ID, cases: []Retained_Switch_Seen_Case, symbols: []Symbol_ID) -> ([dynamic]Symbol_ID, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if enum_type == 0 || u64(enum_type) > u64(len(artifact.types)) {return {}, .Invalid_Type}
	info := artifact.types[int(enum_type) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return {}, .Uncovered_Construct}
	missing := make([dynamic]Symbol_ID, 0, 0, input.scratch)
	member_count := 0
	for row in artifact.enum_values {
		if row.owner != enum_type {continue}
		if row.symbol == 0 || u64(row.symbol) > u64(len(artifact.symbols)) {delete(missing); return {}, .Invalid_Symbol}
		member := artifact.symbols[int(row.symbol) - 1]
		if member.scope != info.members || member.kind != .Constant {delete(missing); return {}, .Uncovered_Construct}
		member_count += 1
		value, value_error := retained_enum_member_exact(input.checker, enum_type, row.symbol)
		if value_error != .None {delete(missing); return {}, value_error}
		if value == 0 || u64(value) > u64(len(checker.values)) {delete(missing); return {}, .Invalid_Value}
		covered := false
		for symbol in symbols {if symbol == row.symbol {covered = true; break}}
		for seen in cases {
			if covered {break}
			if seen.value == 0 || u64(seen.value) > u64(len(checker.values)) {
				delete(missing)
				return {}, .Invalid_Value
			}
			equal, equal_error := exact_compare(.Equal, checker.values[int(value) - 1].value,
			                                    checker.values[int(seen.value) - 1].value, input.scratch)
			if equal_error == .Invalid_Value || equal_error == .Invalid_Kind {
				delete(missing)
				return {}, .Uncovered_Construct
			}
			if equal_error != .None {delete(missing); return {}, equal_error}
			if equal {covered = true; break}
		}
		if !covered {
			if len(missing) == max(int) {delete(missing); return {}, .Too_Large}
			if reserve(&missing, len(missing) + 1) != nil {delete(missing); return {}, .Allocation_Failed}
			append(&missing, row.symbol)
		}
	}
	if member_count == 0 || u64(member_count) != u64(info.enum_next_index) {delete(missing); return {}, .Uncovered_Construct}
	scope_count := 0
	for member in artifact.symbols {
		if member.scope == info.members {scope_count += 1}
	}
	if scope_count != member_count {delete(missing); return {}, .Uncovered_Construct}
	return missing, .None
}

@(private="package", require_results)
retained_stmt_switch_clause :: proc(tree: syntax.Tree, clause: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node_ID, Error) {
	node, node_error := syntax.node(tree, clause)
	if node_error != .None || node.kind != .Case_Clause {return 0, 0, .Invalid_Value}
	operator, operator_error := syntax.first_child(tree, clause)
	if operator_error != .None || operator == 0 {return 0, 0, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return 0, 0, .Invalid_Value}
	operator_token, operator_token_error := syntax.token(tree, operator_node.tokens.start)
	if operator_token_error != .None || operator_token.kind != .Kw_Case {return 0, 0, .Invalid_Value}
	part, part_error := syntax.next_sibling(tree, operator)
	if part_error != .None || part == 0 {return 0, 0, .Invalid_Value}
	part_node, part_node_error := syntax.node(tree, part)
	if part_node_error != .None {return 0, 0, .Invalid_Value}
	values := syntax.Node_ID(0)
	if part_node.kind == .Expression_List {
		values = part
		part, part_error = syntax.next_sibling(tree, part)
		if part_error != .None || part == 0 {return 0, 0, .Invalid_Value}
		part_node, part_node_error = syntax.node(tree, part)
		if part_node_error != .None {return 0, 0, .Invalid_Value}
	}
	if part_node.kind != .Operator || u64(part_node.tokens.end) != u64(part_node.tokens.start) + 1 {
		return 0, 0, .Invalid_Value
	}
	colon, colon_error := syntax.token(tree, part_node.tokens.start)
	if colon_error != .None || colon.kind != .Colon {return 0, 0, .Invalid_Value}
	statements, statements_error := syntax.next_sibling(tree, part)
	if statements_error != .None {return 0, 0, .Invalid_Value}
	if statements != 0 {
		statements_node, statements_node_error := syntax.node(tree, statements)
		if statements_node_error != .None || statements_node.kind != .Case_Body {return 0, 0, .Invalid_Value}
		extra, extra_error := syntax.next_sibling(tree, statements)
		if extra_error != .None || extra != 0 {return 0, 0, .Invalid_Value}
	}
	return values, statements, .None
}
