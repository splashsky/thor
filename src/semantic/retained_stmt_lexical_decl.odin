package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
Retained_Local_Storage :: struct {
	is_static, readonly, in_defer, attribute_findings: bool,
	thread_local: Retained_Foreign_Thread_Local,
}

@(private="package", require_results)
retained_stmt_record_local_storage :: proc(input: Retained_Check_Input, symbol: Symbol_ID, storage: Retained_Local_Storage) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	if artifact.symbols[int(symbol) - 1].kind != .Variable {return .Invalid_Kind}
	artifact.symbols[int(symbol) - 1].static_storage = storage.is_static || storage.thread_local != .None
	artifact.symbols[int(symbol) - 1].readonly_storage = storage.readonly && storage.is_static
	if error := retained_record_thread_local(input.checker, symbol, storage.thread_local); error != .None {return error}
	if data.program_obligations_enabled && !storage.is_static && storage.thread_local == .None {
		entry := artifact.symbols[int(symbol) - 1]
		size, _, extent_error := retained_type_extent(data.artifact, entry.type, input.description)
		if extent_error == .Invalid_Kind || extent_error == .Unresolved || extent_error == .Uncovered_Construct ||
		   extent_error == .None && size > 1 << 18 {
			return retained_program_record_obligation(input.checker, "Stack_Size", entry.span, .Name)
		}
		if extent_error != .None {return extent_error}
	}
	return .None
}

@(private="package", require_results)
retained_stmt_attribute_error :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, message: string) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM070", severity = .Error, primary = span, message = message,
	})
}

@(private="package", require_results)
retained_stmt_storage_attributes :: proc(input: Retained_Check_Input, list: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Local_Storage, Error) {
	storage: Retained_Local_Storage
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, .Invalid_Value}
	seen := make([dynamic]string, 0, 0, input.scratch)
	defer delete(seen)
	group, group_error := syntax.first_child(input.tree, list)
	if group_error != .None {return {}, .Invalid_Value}
	for group != 0 {
		group_node, node_error := syntax.node(input.tree, group)
		operator, operator_error := syntax.first_child(input.tree, group)
		if node_error != .None || group_node.kind != .Attribute_Group || operator_error != .None || operator == 0 {
			return {}, .Invalid_Value
		}
		contents, contents_error := syntax.next_sibling(input.tree, operator)
		if contents_error != .None || contents == 0 {return {}, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(input.tree, contents)
		if contents_node_error != .None {return {}, .Invalid_Value}
		single := contents_node.kind == .Name
		entry := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return {}, retained_uncovered_node(input, report)}
			entry, contents_error = syntax.first_child(input.tree, contents)
			if contents_error != .None {return {}, .Invalid_Value}
		}
		for entry != 0 {
			entry_node, entry_error := syntax.node(input.tree, entry)
			if entry_error != .None {return {}, .Invalid_Value}
			name := entry
			if !single {
				if entry_node.kind != .Attribute_Entry {return {}, .Invalid_Value}
				name, entry_error = syntax.first_child(input.tree, entry)
				if entry_error != .None || name == 0 {return {}, .Invalid_Value}
			}
			name_node, name_error := syntax.node(input.tree, name)
			if name_error != .None || name_node.kind != .Name || name_node.span.end < name_node.span.start ||
			   name_node.span.end > u64(len(view.text)) {return {}, .Invalid_Value}
			spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
			duplicate := false
			for previous in seen {if previous == spelling {duplicate = true; break}}
			if duplicate {
				if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
				if error := retained_attribute_diagnostic(input, entry_node.span, spelling, true, false); error != .None {
					return {}, error
				}
			} else {
				if append(&seen, spelling) != 1 {return {}, .Allocation_Failed}
				argument := syntax.Node_ID(0)
				if !single {
					argument, entry_error = syntax.next_sibling(input.tree, name)
					if entry_error != .None {return {}, .Invalid_Value}
				}
				switch spelling {
				case "static", "rodata":
					if spelling == "static" {storage.is_static = true} else {storage.readonly = true}
					if argument != 0 {
						message := "'static' does not have any parameters"
						if spelling == "rodata" {message = "'rodata' does not have any parameters"}
						if error := retained_stmt_attribute_error(input, report, entry_node.span, message); error != .None {return {}, error}
					}
				case "thread_local":
					exact, present, value_error := retained_foreign_import_attribute_value(input, name, single, report)
					if value_error != .None {return {}, value_error}
					storage.thread_local = .Default
					if present {
						data := (^Retained_Checker_Data)(input.checker)
						value := data.values[int(exact) - 1].value
						if value.kind != .String {
							storage.thread_local = .None
							if error := retained_stmt_attribute_error(input, report, entry_node.span, "Expected either no value or a string for 'thread_local'"); error != .None {
								return {}, error
							}
						} else {
							switch value.string_value {
							case "default": storage.thread_local = .Default
							case "globaldynamic": storage.thread_local = .Global_Dynamic
							case "localdynamic": storage.thread_local = .Local_Dynamic
							case "initialexec": storage.thread_local = .Initial_Exec
							case "localexec": storage.thread_local = .Local_Exec
							case:
								storage.thread_local = .None
								if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
								prefix, suffix := "Invalid thread local model '", "'. Valid models:"
								shown := value.string_value
								for byte, index in shown {
									if byte == 0 {shown = shown[:index]; break}
								}
								if len(shown) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
								message := make([]u8, len(prefix) + len(shown) + len(suffix), input.scratch)
								if message == nil {return {}, .Allocation_Failed}
								at := copy(message, prefix)
								at += copy(message[at:], shown)
								at += copy(message[at:], suffix)
								notes := [?]string{"\tdefault", "\tglobaldynamic", "\tlocaldynamic", "\tinitialexec", "\tlocalexec"}
								record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
									code = "SEM070", severity = .Error, primary = entry_node.span,
									message = string(message[:at]), notes = notes[:],
								})
								delete(message, input.scratch)
								if record_error != .None {return {}, record_error}
							}
						}
					}
				case "tag":
					_, tag_error := retained_constant_tag(input, report, name, entry_node.span, single)
					if tag_error != .None {return {}, tag_error}
				case:
					if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
					prefix, suffix := "Only a variable at file scope can have a '", "'"
					if len(spelling) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
					message := make([]u8, len(prefix) + len(spelling) + len(suffix), input.scratch)
					if message == nil {return {}, .Allocation_Failed}
					at := copy(message, prefix)
					at += copy(message[at:], spelling)
					at += copy(message[at:], suffix)
					record_error := retained_stmt_attribute_error(input, report, entry_node.span, string(message[:at]))
					delete(message, input.scratch)
					if record_error != .None {return {}, record_error}
				}
			}
			if single {break}
			entry, entry_error = syntax.next_sibling(input.tree, entry)
			if entry_error != .None {return {}, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(input.tree, group)
		if group_error != .None {return {}, .Invalid_Value}
	}
	return storage, .None
}

@(private="package", require_results)
retained_body_attributed_declaration :: proc(tree: syntax.Tree, statement: syntax.Node_ID) -> (syntax.Node_ID, Error) {
	node, node_error := syntax.node(tree, statement)
	if node_error != .None {return 0, .Invalid_Value}
	if node.kind != .Attributed_Declaration {return statement, .None}
	list, list_error := syntax.first_child(tree, statement)
	if list_error != .None || list == 0 {return 0, .Invalid_Value}
	list_node, list_node_error := syntax.node(tree, list)
	declaration, declaration_error := syntax.next_sibling(tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List ||
	   declaration_error != .None || declaration == 0 {return 0, .Invalid_Value}
	after, after_error := syntax.next_sibling(tree, declaration)
	if after_error != .None || after != 0 {return 0, .Invalid_Value}
	return declaration, .None
}

@(private="package", require_results)
retained_body_local_binding :: proc(tree: syntax.Tree, declaration: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node_ID, bool, bool, Error) {
	names, names_error := syntax.first_child(tree, declaration)
	if names_error != .None || names == 0 {return 0, 0, false, false, .Invalid_Value}
	names_node, names_node_error := syntax.node(tree, names)
	if names_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	if names_node.kind != .Name_List {return 0, 0, false, false, .None}
	colon, colon_error := syntax.next_sibling(tree, names)
	if colon_error != .None || colon == 0 {return 0, 0, false, false, .Invalid_Value}
	colon_node, colon_node_error := syntax.node(tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator ||
	   u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return 0, 0, false, false, .Invalid_Value}
	colon_token, colon_token_error := syntax.token(tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon {return 0, 0, false, false, .Invalid_Value}
	part, part_error := syntax.next_sibling(tree, colon)
	if part_error != .None || part == 0 {return 0, 0, false, false, .Invalid_Value}
	part_node, part_node_error := syntax.node(tree, part)
	if part_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	if part_node.kind != .Operator {
		part, part_error = syntax.next_sibling(tree, part)
		if part_error != .None {return 0, 0, false, false, .Invalid_Value}
		if part == 0 {return names, 0, false, true, .None}
		part_node, part_node_error = syntax.node(tree, part)
		if part_node_error != .None {return 0, 0, false, false, .Invalid_Value}
	}
	if part_node.kind != .Operator || u64(part_node.tokens.end) != u64(part_node.tokens.start) + 1 {
		return 0, 0, false, false, .None
	}
	token, token_error := syntax.token(tree, part_node.tokens.start)
	if token_error != .None {return 0, 0, false, false, .Invalid_Value}
	if token.kind == .Assign {return names, 0, false, true, .None}
	if token.kind != .Colon {return 0, 0, false, false, .None}
	values, values_error := syntax.next_sibling(tree, part)
	if values_error != .None || values == 0 {return 0, 0, false, false, .Invalid_Value}
	values_node, values_node_error := syntax.node(tree, values)
	next, next_error := syntax.next_sibling(tree, values)
	if values_node_error != .None || next_error != .None {return 0, 0, false, false, .Invalid_Value}
	if values_node.kind != .Expression_List || next != 0 {return 0, 0, false, false, .None}
	return names, values, true, true, .None
}

@(private="package", require_results)
retained_body_constants_registered :: proc(input: Retained_Check_Input, scope: Scope_ID, declaration, names: syntax.Node_ID) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None {return false, .Invalid_Value}
	count := 0
	for name != 0 {
		node, node_error := syntax.node(input.tree, name)
		if node_error != .None || node.kind != .Name || node.span.end < node.span.start ||
		   node.span.end > u64(len(view.text)) {return false, .Invalid_Value}
		text := view.text[int(node.span.start):int(node.span.end)]
		if text == "" || text == "_" {return false, .None}
		matches := 0
		for entry in data.declarations {
			if entry.declaring_scope != scope || entry.collected.declaration != declaration ||
			   entry.collected.value_index != count || entry.collected.file != view.file {continue}
			if entry.collected.symbol == 0 || u64(entry.collected.symbol) > u64(len(artifact.symbols)) {
				return false, .Invalid_Symbol
			}
			symbol := artifact.symbols[int(entry.collected.symbol) - 1]
			if symbol.scope != scope || symbol.span != node.span || member_name(artifact, symbol) != text {
				return false, .None
			}
			matches += 1
		}
		if matches != 1 {return false, .None}
		count += 1
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return false, .Invalid_Value}
	}
	return count != 0, .None
}

@(private="package", require_results)
retained_body_procedure_proven :: proc(input: Retained_Check_Input, entry: Retained_Declaration, operand: Retained_Operand) -> (bool, Error) {
	if input.lexical_body == nil || entry.value_node == 0 || operand.mode != .Value || operand.type == 0 {
		return false, .None
	}
	is_procedure, shape_error := retained_expression_is_procedure(input.tree, entry.value_node)
	if shape_error != .None || !is_procedure {return false, shape_error}
	report: Uncovered_Report
	expression, _, error := retained_procedure_value(input, entry.value_node, &report)
	if error != .None {return false, error}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	for procedure in body.procedures {
		if procedure.owner == entry.collected.symbol && procedure.expression == expression &&
		   procedure.signature == operand.type {
			return true, .None
		}
	}
	return false, .None
}

@(private="package", require_results)
retained_body_collect_constants :: proc(input: Retained_Check_Input, scope: Scope_ID, block: syntax.Node_ID, report: ^Uncovered_Report, depth := 0) -> Error {
	if input.lexical_body == nil {return .None}
	if depth >= 64 {return retained_uncovered_node(input, report)}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if body.procedure_scope == 0 || u64(body.procedure_scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
	file_scope := artifact.scopes[int(body.procedure_scope) - 1].parent
	for file_scope != 0 {
		if u64(file_scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
		if artifact.scopes[int(file_scope) - 1].kind == .File {break}
		file_scope = artifact.scopes[int(file_scope) - 1].parent
	}
	if file_scope == 0 {return .Invalid_Scope}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	child, child_error := syntax.first_child(input.tree, block)
	if child_error != .None {return .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return .Invalid_Value}
		declaration, declaration_error := retained_body_attributed_declaration(input.tree, child)
		if declaration_error != .None {return declaration_error}
		if declaration != child {
			node, node_error = syntax.node(input.tree, declaration)
			if node_error != .None {return .Invalid_Value}
		}
		if node.kind == .Local_Declaration {
			names, values, constant, known, local_error := retained_body_local_binding(input.tree, declaration)
			if local_error != .None {return local_error}
			if known && constant {
				name, name_error := syntax.first_child(input.tree, names)
				value, value_error := syntax.first_child(input.tree, values)
				if name_error != .None || value_error != .None {return .Invalid_Value}
				index := 0
				for name != 0 && value != 0 {
					name_node, name_node_error := syntax.node(input.tree, name)
					if name_node_error != .None || name_node.kind != .Name ||
					   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
						return .Invalid_Value
					}
					text := view.text[int(name_node.span.start):int(name_node.span.end)]
					if text == "" || text == "_" || scope_member(artifact, scope, text, false) != 0 {
						nested := input
						nested.node = child
						return retained_uncovered_node(nested, report)
					}
					if data.program_obligations_enabled && scope != 0 && u64(scope) <= u64(len(artifact.scopes)) &&
					   artifact.scopes[int(scope) - 1].parent == body.procedure_scope &&
					   body.signature != 0 && u64(body.signature) <= u64(len(artifact.types)) {
						results := artifact.types[int(body.signature) - 1].results
						if results != 0 && scope_member(artifact, results, text, false) != 0 {
							if obligation_error := retained_program_record_obligation(input.checker, "Named_Result_Shadow", name_node.span, name_node.kind); obligation_error != .None {
								return obligation_error
							}
						}
					}
					symbol, symbol_error := artifact_symbol(data.artifact, text, scope, .Constant, 0, false, name_node.span)
					if symbol_error != .None {return symbol_error}
					if register_error := retained_register_lexical_declaration(
						input.checker, file_scope, {symbol, view.file, declaration, index}, body.signature,
					); register_error != .None {return register_error}
					index += 1
					name, name_error = syntax.next_sibling(input.tree, name)
					value, value_error = syntax.next_sibling(input.tree, value)
					if name_error != .None || value_error != .None {return .Invalid_Value}
				}
				if name != 0 || value != 0 || index == 0 {
					nested := input
					nested.node = child
					return retained_uncovered_node(nested, report)
				}
			}
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return .Invalid_Value}
	}
	child, child_error = syntax.first_child(input.tree, block)
	if child_error != .None {return .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return .Invalid_Value}
		nested := input
		nested.scope, nested.node = scope, child
		for node.kind == .Checking_Statement {
			inner, inner_error := retained_checking_statement_inner(nested)
			if inner_error == .Uncovered_Construct {return retained_uncovered_node(nested, report)}
			if inner_error != .None {return inner_error}
			nested = inner
			node, node_error = syntax.node(input.tree, nested.node)
			if node_error != .None {return .Invalid_Value}
		}
		if node.kind == .When_Statement {
			if error := retained_body_prepare_when(nested, report, depth + 1); error != .None {return error}
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return .Invalid_Value}
	}
	return .None
}

@(private="package", require_results)
retained_body_prepare_lexical_scope :: proc(input: Retained_Check_Input, scope: Scope_ID, node: syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	if error := retained_body_note_lexical_scope(input, scope, node); error != .None {return error}
	if error := retained_body_collect_constants(input, scope, node, report); error != .None {return error}
	if input.lexical_body == nil {return .None}
	data := (^Retained_Checker_Data)(input.checker)
	count := len(data.declarations)
	for index in 0..<count {
		entry := data.declarations[index]
		if entry.declaring_scope != scope {continue}
		nested := input
		nested.scope, nested.node, nested.diagnostics = scope, entry.collected.declaration, nil
		type_node := syntax.Node_ID(0)
		value_node, value_error := retained_declaration_value_node(nested, entry.collected, &type_node, report)
		if value_error != .None {return value_error}
		_, value, unwrap_error := retained_builtin_unparen(input.tree, value_node)
		if unwrap_error != .None {return unwrap_error}
		if type_node == 0 && value.kind == .Procedure_Expression {nested.diagnostics = input.diagnostics}
		operand, error := retained_resolve_declaration(nested, entry.collected.symbol, report)
		if error != .None {return error}
		if operand.mode != .Constant && operand.mode != .Procedure_Group && operand.mode != .Type && operand.mode != .Builtin {
			proven, proof_error := retained_body_procedure_proven(nested, data.declarations[index], operand)
			if proof_error != .None {return proof_error}
			if !proven {return retained_uncovered_node(nested, report)}
		}
	}
	return .None
}

@(private="package", require_results)
retained_body_constant_statement :: proc(input: Retained_Check_Input, statement: syntax.Node_ID) -> (bool, Error) {
	if input.lexical_body == nil {return false, .None}
	declaration, declaration_error := retained_body_attributed_declaration(input.tree, statement)
	if declaration_error != .None {return false, declaration_error}
	node, node_error := syntax.node(input.tree, declaration)
	if node_error != .None {return false, .Invalid_Value}
	if node.kind != .Local_Declaration {return false, .None}
	names, _, constant, known, binding_error := retained_body_local_binding(input.tree, declaration)
	if binding_error != .None {return false, binding_error}
	if !known || !constant {return false, .None}
	body := (^Retained_Lexical_Body_Data)(input.lexical_body)
	scope := Scope_ID(0)
	for entry in body.scopes {
		if entry.scope == input.scope && entry.scope != body.procedure_scope {
			if scope != 0 {return false, .Invalid_Scope}
			scope = entry.scope
		}
	}
	if scope == 0 {return false, .None}
	matched, match_error := retained_body_constants_registered(input, scope, declaration, names)
	if match_error != .None || !matched {return false, match_error}
	data := (^Retained_Checker_Data)(input.checker)
	for entry in data.declarations {
		if entry.declaring_scope != scope || entry.collected.declaration != declaration {continue}
		if entry.state != .Resolved {return false, .None}
		if entry.operand.mode == .Constant || entry.operand.mode == .Procedure_Group ||
		   entry.operand.mode == .Type || entry.operand.mode == .Builtin {continue}
		proven, proof_error := retained_body_procedure_proven(input, entry, entry.operand)
		if proof_error != .None || !proven {return false, proof_error}
	}
	return true, .None
}

@(private="package")
retained_stmt_attributed :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	constant, error := retained_body_constant_statement(input, input.node)
	if error != .None {return error}
	if constant {return .None}
	declaration, declaration_error := retained_body_attributed_declaration(input.tree, input.node)
	if declaration_error != .None {return declaration_error}
	node, node_error := syntax.node(input.tree, declaration)
	if node_error != .None {return .Invalid_Value}
	if node.kind != .Local_Declaration {return retained_uncovered_node(input, report)}
	in_defer := false
	for parent := node.parent; parent != 0; {
		outer, outer_error := syntax.node(input.tree, parent)
		if outer_error != .None {return .Invalid_Value}
		if outer.kind == .Defer_Statement {in_defer = true}
		if outer.kind == .Procedure_Expression {break}
		parent = outer.parent
	}
	list, list_error := syntax.first_child(input.tree, input.node)
	if list_error != .None || list == 0 {return .Invalid_Value}
	before := 0
	if input.diagnostics != nil {before = input.diagnostics.message_count}
	storage, storage_error := retained_stmt_storage_attributes(input, list, report)
	if storage_error != .None {return storage_error}
	storage.in_defer = in_defer
	storage.attribute_findings = input.diagnostics != nil && input.diagnostics.message_count != before
	nested := input
	nested.node = declaration
	return retained_stmt_declaration_storage(nested, report, storage)
}
