package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
Retained_Thread_Local_Entry :: struct {
	symbol: Symbol_ID,
	model: Retained_Foreign_Thread_Local,
}

@(private="package", require_results)
retained_record_thread_local :: proc(checker: Retained_Checker, symbol: Symbol_ID, model: Retained_Foreign_Thread_Local) -> Error {
	if model == .None {return .None}
	data := (^Retained_Checker_Data)(checker)
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return kind_error}
	if kind != .Variable {return .Invalid_Kind}
	for entry in data.thread_local_variables {
		if entry.symbol != symbol {continue}
		if entry.model != model {return .Invalid_Value}
		return .None
	}
	if data.thread_local_variables == nil {
		entries, allocation_error := make([dynamic]Retained_Thread_Local_Entry, 0, 4, data.allocator)
		if allocation_error != nil || cap(entries) < 4 {delete(entries); return .Allocation_Failed}
		data.thread_local_variables = entries
	}
	if len(data.thread_local_variables) == max(int) {return .Too_Large}
	if reserve(&data.thread_local_variables, len(data.thread_local_variables) + 1) != nil {return .Allocation_Failed}
	append(&data.thread_local_variables, Retained_Thread_Local_Entry{symbol, model})
	return .None
}

@(private="package")
retained_validate_entity_kind :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> Error {
	data := (^Retained_Checker_Data)(checker)
	kind, error := symbol_kind(data.artifact, symbol)
	if error != .None {return error}
	entry, found, index_error := retained_generic_declaration(data, symbol)
	if index_error != .None {return index_error}
	if found && entry.variable != (kind == .Variable) {return .Invalid_Value}
	return .None
}

@(private="package")
retained_resolve_type_alias_declaration :: proc(input: Retained_Check_Input, index: int, operand: Retained_Operand, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if index < 0 || index >= len(data.declarations) {return {}, .Invalid_Value}
	entry := data.declarations[index]
	declaration, declaration_error := syntax.node(input.tree, entry.collected.declaration)
	if declaration_error != .None {return {}, .Invalid_Value}
	if entry.declaring_scope != entry.file_scope || entry.collected.value_index != 0 ||
	   entry.typed || declaration.kind != .Value_Declaration {
		return {}, retained_uncovered_node(input, report)
	}
	if context_error := retained_validate_type_declaration_context(input, entry, report); context_error != .None {
		return {}, context_error
	}
	names := 0
	part, part_error := syntax.first_child(input.tree, entry.collected.declaration)
	if part_error != .None {return {}, .Invalid_Value}
	for part != 0 {
		node, node_error := syntax.node(input.tree, part)
		if node_error != .None {return {}, .Invalid_Value}
		if node.kind == .Name {names += 1}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return {}, .Invalid_Value}
	}
	if names != 1 || operand.mode != .Type || operand.type == 0 {
		return {}, retained_uncovered_node(input, report)
	}
	allowed, allowed_error := retained_decl_type_allowed(data.artifact, operand.type)
	if allowed_error == .Invalid_Kind {return {}, retained_uncovered_node(input, report)}
	if allowed_error != .None {return {}, allowed_error}
	if !allowed {
		if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		message := "'any' cannot be aliased"
		if info.kind == .Typeid || info.kind == .Basic && info.basic.typed == .Typeid {
			message = "'typeid' cannot be aliased"
		} else if info.kind != .Any && (info.kind != .Basic || info.basic.typed != .Any) {
			return {}, .Invalid_Kind
		}
		expression, node, expression_error := retained_builtin_unparen(input.tree, entry.value_node)
		if expression_error != .None {return {}, expression_error}
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = node.span, message = message,
		}); diagnostic_error != .None {return {}, diagnostic_error}
		invalid := Retained_Operand{mode = .Invalid, provenance = {expression, node.span}}
		data.declarations[index].operand = invalid
		data.declarations[index].state = .Failed
		return invalid, .None
	}
	symbol := entry.collected.symbol
	info := artifact.symbols[int(symbol) - 1]
	if info.kind != .Constant || info.type != 0 || info.no_alias || info.by_ptr ||
	   info.no_capture || info.any_int {return {}, .Invalid_Value}
	for default in artifact.defaults {
		if default.symbol == symbol && default.is_nil {return {}, .Invalid_Value}
	}
	if error := artifact_assign_symbol_type(data.artifact, symbol, operand.type); error != .None {return {}, error}
	if error := artifact_assign_symbol_kind(data.artifact, symbol, .Type_Name); error != .None {return {}, error}
	if error := artifact_mark_symbol_alias(data.artifact, symbol); error != .None {return {}, error}
	alias := operand
	alias.symbol = symbol
	data.declarations[index].operand = alias
	data.declarations[index].state = .Resolved
	return alias, .None
}

@(private="package")
retained_resolve_alias_declaration :: proc(input: Retained_Check_Input, index: int, operand: Retained_Operand, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if index < 0 || index >= len(data.declarations) {return {}, .Invalid_Value}
	entry := data.declarations[index]
	declaration, declaration_error := syntax.node(input.tree, entry.collected.declaration)
	if declaration_error != .None {return {}, .Invalid_Value}
	if entry.declaring_scope != entry.file_scope && operand.mode != .Procedure_Group && operand.mode != .Builtin ||
	   entry.typed || declaration.kind != .Value_Declaration && declaration.kind != .Local_Declaration {
		return {}, retained_uncovered_node(input, report)
	}
	if entry.declaring_scope == entry.file_scope && declaration.parent != 1 && !entry.conditional_selected {
		return {}, retained_uncovered_node(input, report)
	}
	if declaration.parent != 1 {
		parent, parent_error := syntax.node(input.tree, declaration.parent)
		if parent_error != .None {return {}, .Invalid_Value}
		if parent.kind == .Attributed_Declaration {return {}, retained_uncovered_node(input, report)}
	}
	symbol := entry.collected.symbol
	if artifact.symbols[int(symbol) - 1].kind != .Constant || artifact.symbols[int(symbol) - 1].type != 0 {
		return {}, .Invalid_Value
	}
	alias := operand
	#partial switch operand.mode {
	case .Value:
		if operand.symbol == 0 || operand.type == 0 || u64(operand.symbol) > u64(len(artifact.symbols)) {
			return {}, retained_uncovered_node(input, report)
		}
		target := artifact.symbols[int(operand.symbol) - 1]
		if target.kind != .Procedure || target.type != operand.type {return {}, retained_uncovered_node(input, report)}
		base, base_error := retained_underlying_type(data.artifact, operand.type)
		if base_error != .None {return {}, base_error}
		if artifact.types[int(base) - 1].kind != .Proc {return {}, retained_uncovered_node(input, report)}
		path: [65]Type_ID
		if !retained_type_proven(artifact, operand.type, &path, 0) {return {}, retained_uncovered_node(input, report)}
		if type_error := artifact_assign_symbol_type(data.artifact, symbol, operand.type); type_error != .None {
			return {}, type_error
		}
	case .Generic_Procedure:
		if operand.symbol == 0 || u64(operand.symbol) > u64(len(artifact.symbols)) || operand.type != 0 ||
		   operand.exact != 0 || operand.builtin != 0 ||
		   artifact.symbols[int(operand.symbol) - 1].kind != .Procedure ||
		   artifact.symbols[int(operand.symbol) - 1].type != 0 {
			return {}, retained_uncovered_node(input, report)
		}
	case .Builtin:
		if operand.builtin == 0 || operand.type != 0 || operand.exact != 0 {
			return {}, retained_uncovered_node(input, report)
		}
		alias.symbol = symbol
	case .Import_Name:
		if operand.type != 0 || operand.exact != 0 {return {}, retained_uncovered_node(input, report)}
		_, target_error := retained_import_target(input.checker, operand.symbol)
		if target_error == .Unresolved {return {}, retained_uncovered_node(input, report)}
		if target_error != .None {return {}, target_error}
	case .Procedure_Group:
		if operand.symbol == 0 || u64(operand.symbol) > u64(len(artifact.symbols)) ||
		   artifact.symbols[int(operand.symbol) - 1].kind != .Procedure_Group || operand.type != 0 {
			return {}, retained_uncovered_node(input, report)
		}
		start := len(artifact.group_members)
		count := 0
		for member in artifact.group_members {
			if member.group == operand.symbol {count += 1}
		}
		if count == 0 {return {}, retained_uncovered_node(input, report)}
		if count > max(int) - start || u64(start) + u64(count) > u64(max(u32)) {return {}, .Too_Large}
		if reserve(&artifact.group_members, start + count) != nil {return {}, .Allocation_Failed}
		if kind_error := artifact_assign_symbol_kind(data.artifact, symbol, .Procedure_Group); kind_error != .None {
			return {}, kind_error
		}
		for member_index in 0..<start {
			member := artifact.group_members[member_index]
			if member.group != operand.symbol {continue}
			if member_error := artifact_proc_group_member(data.artifact, symbol, member.member); member_error != .None {
				resize(&artifact.group_members, start)
				_ = artifact_assign_symbol_kind(data.artifact, symbol, .Constant)
				return {}, member_error
			}
		}
		alias.symbol = symbol
	case:
		return {}, retained_uncovered_node(input, report)
	}
	data.declarations[index].operand = alias
	data.declarations[index].state = .Resolved
	return alias, .None
}

@(require_results)
retained_prepare_entity_procedure :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (Type_ID, syntax.Node_Ref, syntax.Node_Ref, Error) {
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return 0, {}, {}, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	kind, kind_error := symbol_kind(data.artifact, symbol)
	if kind_error != .None {return 0, {}, {}, kind_error}
	if kind != .Procedure {return 0, {}, {}, .Invalid_Kind}
	index, found, index_error := retained_declaration_index(data, symbol)
	if index_error != .None {return 0, {}, {}, index_error}
	if !found {return 0, {}, {}, .Unresolved}
	entry := data.declarations[index]
	if entry.variable {return 0, {}, {}, .Invalid_Value}
	file_index := -1
	for file, i in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return 0, {}, {}, .Invalid_Value}
		file_index = i
	}
	if file_index < 0 {return 0, {}, {}, retained_uncovered_node(input, report)}
	declaration_input, context_error := retained_declaration_input(input, entry, input.declaration_files[file_index], report)
	if context_error != .None {return 0, {}, {}, context_error}
	type_node := syntax.Node_ID(0)
	expression, value_error := retained_declaration_value_node(declaration_input, entry.collected, &type_node, report)
	if value_error != .None {return 0, {}, {}, value_error}
	if type_node != 0 {return 0, {}, {}, retained_uncovered_node(declaration_input, report)}
	expression, _, value_error = retained_procedure_value(declaration_input, expression, report)
	if value_error != .None {return 0, {}, {}, value_error}
	declaration_input.node = expression
	signature, body, signature_error := retained_prepare_procedure_signature(declaration_input, report)
	if signature_error != .None {return 0, {}, {}, signature_error}
	expression_node, expression_error := syntax.node(declaration_input.tree, expression)
	body_node, body_error := syntax.node(declaration_input.tree, body)
	if expression_error != .None || body_error != .None {return 0, {}, {}, .Invalid_Value}
	return signature, {expression, expression_node.span}, {body, body_node.span}, .None
}

@(require_results)
retained_resolve_entity :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return {}, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	index, found, index_error := retained_declaration_index(data, symbol)
	if index_error != .None {return {}, index_error}
	if !found {
		if symbol == data.intrinsic_atomic_order_symbol {
			_, type, order_error := retained_intrinsics_atomic_memory_order(input.checker)
			if order_error != .None {return {}, order_error}
			return {mode = .Type, symbol = symbol, type = type}, .None
		}
		return {}, .Unresolved
	}
	entry := data.declarations[index]
	is_variable := artifact.symbols[int(symbol) - 1].kind == .Variable
	if entry.variable != is_variable {return {}, .Invalid_Value}
	if !is_variable {return retained_resolve_declaration(input, symbol, report)}
	switch entry.state {
	case .Resolved:
		if entry.operand.mode != .Variable || entry.operand.type == 0 ||
		   artifact.symbols[int(symbol) - 1].type != entry.operand.type {
			return {}, .Invalid_Value
		}
		return entry.operand, .None
	case .Failed:
		if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
		return entry.operand, .None
	case .Resolving:
		return retained_declaration_cycle(input, index, report)
	case .Constructed:
		return {}, .Invalid_Value
	case .Unresolved:
	}
	if artifact.symbols[int(symbol) - 1].type != 0 {return {}, .Invalid_Value}
	file_index := -1
	for file, i in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return {}, .Invalid_Value}
		file_index = i
	}
	if file_index < 0 {return {}, retained_uncovered_node(input, report)}
	declaration_input, context_error := retained_declaration_input(input, entry, input.declaration_files[file_index], report)
	if context_error != .None {return {}, context_error}
	declaration, declaration_error := retained_check_node(declaration_input, report)
	if declaration_error != .None {return {}, declaration_error}
	if declaration.kind != .Value_Declaration {
		return {}, retained_uncovered_node(declaration_input, report)
	}
	thread_local := Retained_Foreign_Thread_Local.None
	readonly := false
	if declaration.parent != 1 {
		parent, parent_error := syntax.node(declaration_input.tree, declaration.parent)
		if parent_error != .None {return {}, .Invalid_Value}
		if parent.kind == .Attributed_Declaration {
			if parent.parent != 1 && !entry.conditional_selected {return {}, retained_uncovered_node(declaration_input, report)}
			list, list_error := syntax.first_child(declaration_input.tree, declaration.parent)
			if list_error != .None || list == 0 {return {}, .Invalid_Value}
			view, view_error := source.view(declaration_input.snapshot)
			if view_error != .None {return {}, .Invalid_Value}
			only_variable := true
			private, file_private, supported, visibility_error := retained_attributed_visibility(
				declaration_input.tree, list, view.text, declaration_input.text_reader, nil, nil, &only_variable, &thread_local, &readonly,
			)
			if visibility_error == .Uncovered_Construct {return {}, retained_uncovered_node(declaration_input, report)}
			if visibility_error != .None {return {}, visibility_error}
			if !supported || !only_variable || !private && thread_local == .None && !readonly {return {}, retained_uncovered_node(declaration_input, report)}
			if private {
				if visibility_error = retained_validate_collected_visibility(declaration_input, file_private, report); visibility_error != .None {
					return {}, visibility_error
				}
			}
		} else if !entry.conditional_selected {
			return {}, retained_uncovered_node(declaration_input, report)
		}
	}
	names := 0
	part, part_error := syntax.first_child(declaration_input.tree, entry.collected.declaration)
	if part_error != .None {return {}, .Invalid_Value}
	for part != 0 {
		node, node_error := syntax.node(declaration_input.tree, part)
		if node_error != .None {return {}, .Invalid_Value}
		if node.kind == .Name {names += 1}
		part, part_error = syntax.next_sibling(declaration_input.tree, part)
		if part_error != .None {return {}, .Invalid_Value}
	}
	type_node := syntax.Node_ID(0)
	value_node, value_error := retained_declaration_value_node(declaration_input, entry.collected, &type_node, report, true)
	if value_error != .None {return {}, value_error}
	if thread_local != .None && value_node != 0 {return {}, retained_uncovered_node(declaration_input, report)}
	if value_node != 0 && (names != 1 || entry.collected.value_index != 0) {
		return {}, retained_uncovered_node(declaration_input, report)
	}
	parent := data.active_declaration
	data.declarations[index].parent = parent
	data.declarations[index].value_node = value_node
	data.declarations[index].typed = type_node != 0
	data.declarations[index].state = .Resolving
	data.active_declaration = index + 1
	defer {
		data.active_declaration = parent
		if data.declarations[index].state == .Resolving {
			data.declarations[index].state = .Unresolved
		}
	}
	destination := Type_ID(0)
	if type_node != 0 {
		declaration_input.node = type_node
		diagnostics_before := 0
		if input.diagnostics != nil {diagnostics_before = input.diagnostics.message_count}
		type_error: Error
		destination, type_error = retained_resolve_type(declaration_input, report)
		if type_error != .None {return {}, type_error}
		if value_node == 0 {
			if input.diagnostics != nil && input.diagnostics.message_count != diagnostics_before {
				operand := Retained_Operand{mode = .Invalid}
				data.declarations[index].operand = operand
				data.declarations[index].state = .Failed
				return operand, .None
			}
			path: [65]Type_ID
			if !retained_type_proven(artifact, destination, &path, 0) {
				return {}, retained_uncovered_node(declaration_input, report)
			}
			base, base_error := retained_underlying_type(data.artifact, destination)
			if base_error != .None {return {}, base_error}
			info := artifact.types[int(base) - 1]
			if info.kind == .Union {
				has_variant := false
				for member in artifact.symbols {
					if member.scope == info.members {has_variant = true; break}
				}
				if !has_variant {return {}, retained_uncovered_node(declaration_input, report)}
			}
			if record_error := retained_record_thread_local(input.checker, symbol, thread_local); record_error != .None {
				return {}, record_error
			}
			if assign_error := artifact_assign_symbol_type(data.artifact, symbol, destination); assign_error != .None {
				return {}, assign_error
			}
			if readonly {
				artifact.symbols[int(symbol) - 1].static_storage = true
				artifact.symbols[int(symbol) - 1].readonly_storage = true
			}
			operand := Retained_Operand{mode = .Variable, type = destination, symbol = symbol, writable_indirect = !readonly}
			data.declarations[index].operand = operand
			data.declarations[index].state = .Resolved
			return operand, .None
		}
		path: [65]Type_ID
		if !retained_type_proven(artifact, destination, &path, 0) {
			return {}, retained_uncovered_node(declaration_input, report)
		}
		declaration_input.expected_type = destination
	}
	declaration_input.node = value_node
	value, check_error := check_retained_expression(declaration_input, report)
	if check_error != .None {return {}, check_error}
	if data.declarations[index].state == .Failed {return data.declarations[index].operand, .None}
	if readonly && value.mode != .Constant {return {}, retained_uncovered_node(declaration_input, report)}
	if value.mode != .Constant && value.mode != .Value && value.mode != .Variable {
		return {}, retained_uncovered_node(declaration_input, report)
	}
	is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, value)
	if tuple_error != .None {return {}, tuple_error}
	if is_tuple {return {}, retained_uncovered_node(declaration_input, report)}
	assigned, assignment_error := retained_check_assignment(declaration_input, value, destination, "variable declaration", false, report)
	if assignment_error != .None {return {}, assignment_error}
	if assigned.mode == .Invalid || assigned.type == 0 {
		return {}, retained_uncovered_node(declaration_input, report)
	}
	variable_type := assigned.type
	if destination != 0 {variable_type = destination}
	path: [65]Type_ID
	if !retained_type_proven(artifact, variable_type, &path, 0) {
		return {}, retained_uncovered_node(declaration_input, report)
	}
	if type_error := artifact_assign_symbol_type(data.artifact, symbol, variable_type); type_error != .None {
		return {}, type_error
	}
	if readonly {
		artifact.symbols[int(symbol) - 1].static_storage = true
		artifact.symbols[int(symbol) - 1].readonly_storage = true
	}
	operand := Retained_Operand{mode = .Variable, type = variable_type, symbol = symbol, writable_indirect = !readonly}
	data.declarations[index].operand = operand
	data.declarations[index].state = .Resolved
	return operand, .None
}
