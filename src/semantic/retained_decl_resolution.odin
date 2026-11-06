package semantic

import "../source"
import "../syntax"

Retained_Declaration_File :: struct {
	file: source.File_ID,
	scope: Scope_ID,
	snapshot: source.Snapshot,
	tree: syntax.Tree,
	number_reader: Number_Literal_Reader,
	text_reader: Text_Literal_Reader,
}

@(private="package")
Retained_Declaration_State :: enum {
	Unresolved,
	Resolving,
	Constructed,
	Resolved,
	Failed,
}

@(private="package")
Retained_Declaration :: struct {
	collected: Collected_Declaration,
	file_scope: Scope_ID,
	declaring_scope: Scope_ID,
	enclosing_procedure: Type_ID,
	state: Retained_Declaration_State,
	operand: Retained_Operand,
	parent: int,
	value_node: syntax.Node_ID,
	named_enum_owner: Type_ID,
	named_type_owner: Type_ID,
	typed: bool,
	attribute_errors: bool,
	variable: bool,
	conditional_epoch: u64,
	conditional_clean: bool,
	conditional_selected: bool,
	type_parent_indirect: bool,
	type_parent_known: bool,
	incomplete_type_dependency: bool,
	type_parent_frame_start, type_parent_frame_count: int,
}

@(require_results)
retained_register_declaration :: proc(checker: Retained_Checker, file_scope: Scope_ID, declaration: Collected_Declaration) -> Error {
	return retained_register_declaration_in_scope(checker, file_scope, declaration, false, 0)
}

@(require_results)
retained_register_entity_declaration :: proc(checker: Retained_Checker, file_scope: Scope_ID, declaration: Collected_Declaration) -> Error {
	return retained_register_declaration_in_scope(checker, file_scope, declaration, false, 0, true)
}

@(require_results)
retained_register_lexical_declaration :: proc(checker: Retained_Checker, file_scope: Scope_ID, declaration: Collected_Declaration, enclosing_procedure := Type_ID(0)) -> Error {
	return retained_register_declaration_in_scope(checker, file_scope, declaration, true, enclosing_procedure)
}

@(private="package", require_results)
retained_register_declaration_in_scope :: proc(checker: Retained_Checker, file_scope: Scope_ID, declaration: Collected_Declaration, lexical: bool, enclosing_procedure: Type_ID, allow_variable := false) -> Error {
	if checker == nil {return .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	if file_scope == 0 || u64(file_scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(file_scope) - 1].kind != .File {
		return .Invalid_Scope
	}
	parent := artifact.scopes[int(file_scope) - 1].parent
	if parent == 0 || u64(parent) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(parent) - 1].kind != .Package {
		return .Invalid_Scope
	}
	if declaration.symbol == 0 || u64(declaration.symbol) > u64(len(artifact.symbols)) {
		return .Invalid_Symbol
	}
	symbol := artifact.symbols[int(declaration.symbol) - 1]
	if symbol.kind != .Constant && symbol.kind != .Type_Name &&
	   (symbol.kind != .Procedure || lexical) &&
	   (symbol.kind != .Variable || lexical || !allow_variable) {return .Invalid_Kind}
	declaring_scope := file_scope
	if lexical {
		if enclosing_procedure != 0 {
			if u64(enclosing_procedure) > u64(len(artifact.types)) {return .Invalid_Type}
			signature := artifact.types[int(enclosing_procedure) - 1]
			if signature.kind != .Proc || !signature.retained_proc {return .Invalid_Type}
		}
		declaring_scope = symbol.scope
		if declaring_scope == 0 || u64(declaring_scope) > u64(len(artifact.scopes)) {return .Invalid_Scope}
		kind := artifact.scopes[int(declaring_scope) - 1].kind
		if kind != .Procedure && kind != .Block && kind != .Nested {return .Invalid_Scope}
		current := declaring_scope
		for current != file_scope && current != 0 {
			current = artifact.scopes[int(current) - 1].parent
		}
		if current != file_scope {return .Invalid_Scope}
	} else if symbol.scope != file_scope && symbol.scope != parent {
		return .Invalid_Scope
	}
	if declaration.file == 0 || declaration.file != symbol.span.file ||
	   declaration.declaration == 0 || declaration.value_index < 0 {
		return .Invalid_Value
	}
	previous_index, previous_found, index_error := retained_declaration_index(data, declaration.symbol)
	if index_error != .None {return index_error}
	if previous_found {
		previous := &data.declarations[previous_index]
		if previous.variable != (symbol.kind == .Variable) {return .Invalid_Value}
		if previous.file_scope == file_scope && previous.declaring_scope == declaring_scope &&
		   previous.collected == declaration {
			if previous.enclosing_procedure == enclosing_procedure {return .None}
			if previous.enclosing_procedure == 0 && enclosing_procedure != 0 && previous.state == .Unresolved {
				previous.enclosing_procedure = enclosing_procedure
				return .None
			}
		}
		return .Invalid_Value
	}
	if symbol.kind == .Type_Name && (!allow_variable || symbol.type != 0) {return .Invalid_Kind}
	if symbol.kind == .Variable && symbol.type != 0 {return .Invalid_Type}
	if len(data.declarations) == max(int) {return .Too_Large}
	if reserve(&data.declarations, len(data.declarations) + 1) != nil {return .Allocation_Failed}
	append(&data.declarations, Retained_Declaration{
		collected = declaration, file_scope = file_scope, declaring_scope = declaring_scope,
		enclosing_procedure = enclosing_procedure, variable = symbol.kind == .Variable,
	})
	return .None
}

@(private="package", require_results)
retained_declaration_input :: proc(input: Retained_Check_Input, entry: Retained_Declaration, file: Retained_Declaration_File, report: ^Uncovered_Report) -> (Retained_Check_Input, Error) {
	if file.scope != entry.file_scope {return {}, .Invalid_Scope}
	if entry.declaring_scope != entry.file_scope && entry.enclosing_procedure == 0 {
		return {}, retained_uncovered_node(input, report)
	}
	declaration_input := input
	declaration_input.tree = file.tree
	declaration_input.snapshot = file.snapshot
	declaration_input.scope = entry.declaring_scope
	declaration_input.enclosing_procedure = entry.enclosing_procedure
	declaration_input.signature_scope = 0
	declaration_input.context_availability = .Unknown
	declaration_input.foreign_syntax = false
	declaration_input.foreign_proc_declaration = 0
	declaration_input.foreign_default_convention = ""
	declaration_input.named_enum_owner = 0
	declaration_input.named_enum_root = 0
	declaration_input.retention_owner = entry.collected.symbol
	declaration_input.node = entry.collected.declaration
	declaration_input.expected_type = 0
	declaration_input.number_reader = file.number_reader
	declaration_input.text_reader = file.text_reader
	if input.lexical_body != nil {
		declaration_input.lexical_body = nil
		if entry.declaring_scope != entry.file_scope {
			for current := input.lexical_body; current != nil; {
				body := (^Retained_Lexical_Body_Data)(current)
				if body.tree != file.tree || body.snapshot != file.snapshot {return {}, retained_uncovered_node(input, report)}
				for scope in body.scopes {
					if scope.scope == entry.declaring_scope {
						declaration_input.lexical_body = current
						break
					}
				}
				if declaration_input.lexical_body != nil {break}
				current = body.parent
			}
			if declaration_input.lexical_body == nil {return {}, retained_uncovered_node(input, report)}
		}
	}
	return declaration_input, .None
}

@(private="package", require_results)
retained_declaration_value_node :: proc(input: Retained_Check_Input, declaration: Collected_Declaration, type_node: ^syntax.Node_ID, report: ^Uncovered_Report, allow_missing := false) -> (syntax.Node_ID, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	node, node_error := syntax.node(input.tree, declaration.declaration)
	if node_error != .None {return 0, .Invalid_Value}
	if node.kind == .Foreign_Value_Declaration {return 0, retained_uncovered_node(input, report)}
	symbol := artifact.symbols[int(declaration.symbol) - 1]
	scope_kind := artifact.scopes[int(symbol.scope) - 1].kind
	if node.kind == .Local_Declaration {
		if scope_kind != .Procedure && scope_kind != .Block && scope_kind != .Nested {return 0, .Invalid_Value}
		return retained_local_declaration_value_node(input, declaration, type_node, report)
	}
	if node.kind != .Value_Declaration {return 0, .Invalid_Value}
	if scope_kind != .File && scope_kind != .Package {return 0, .Invalid_Value}
	if node.span.file != declaration.file {return 0, .Invalid_Value}
	names := 0
	name_matched := false
	value_region := syntax.Node_ID(0)
	type_region := syntax.Node_ID(0)
	child, child_error := syntax.first_child(input.tree, declaration.declaration)
	if child_error != .None {return 0, .Invalid_Value}
	for child != 0 {
		part, part_error := syntax.node(input.tree, child)
		if part_error != .None {return 0, .Invalid_Value}
		#partial switch part.kind {
		case .Name:
			if names == declaration.value_index && part.span == symbol.span {name_matched = true}
			names += 1
		case .Type_Region:
			if type_region != 0 {return 0, .Invalid_Value}
			type_region = child
		case .Value_Region:
			if value_region != 0 {return 0, .Invalid_Value}
			value_region = child
		case:
			return 0, .Invalid_Value
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return 0, .Invalid_Value}
	}
	if !name_matched {return 0, .Invalid_Value}
	if value_region == 0 {
		if allow_missing && symbol.kind == .Variable && type_region != 0 {
			type_node^ = type_region
			return 0, .None
		}
		if symbol.kind == .Variable {return 0, retained_uncovered_node(input, report)}
		return 0, .Invalid_Value
	}
	region, region_error := syntax.node(input.tree, value_region)
	if region_error != .None || region.tokens.start == 0 {return 0, .Invalid_Value}
	marker, marker_error := syntax.token(input.tree, syntax.Token_Index(int(region.tokens.start) - 1))
	if marker_error != .None || (symbol.kind == .Variable && marker.kind != .Assign) ||
	   (symbol.kind != .Variable && marker.kind != .Colon) {
		return 0, .Invalid_Value
	}
	list, list_error := syntax.first_child(input.tree, value_region)
	if list_error != .None || list == 0 {return 0, .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	next, next_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || list_node.kind != .Expression_List || next_error != .None || next != 0 {
		return 0, .Invalid_Value
	}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None {return 0, .Invalid_Value}
	target := syntax.Node_ID(0)
	count := 0
	for expression != 0 {
		if count == declaration.value_index {target = expression}
		count += 1
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return 0, .Invalid_Value}
	}
	if count != names || target == 0 {return 0, retained_uncovered_node(input, report)}
	type_node^ = type_region
	return target, .None
}

@(require_results)
retained_resolve_declaration :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if _, input_error := retained_check_node(input, report); input_error != .None {return {}, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	emitted := make([]bool, len(data.type_cycles), input.scratch)
	if len(data.type_cycles) != 0 && emitted == nil {return {}, .Allocation_Failed}
	defer delete(emitted, input.scratch)
	for cycle, i in data.type_cycles {emitted[i] = cycle.emitted}
	snapshot := Retained_Diagnostic_Sink{}
	if input.diagnostics != nil {snapshot = input.diagnostics^}
	operand, error := retained_resolve_declaration_internal(input, symbol, report, false)
	if error != .None {
		changed := false
		for &cycle, i in data.type_cycles {
			previous := emitted[i] if i < len(emitted) else false
			if cycle.emitted != previous {changed = true}
			cycle.emitted = previous
		}
		if changed && input.diagnostics != nil && error != .Diagnostic_Limit {
			input.diagnostics.message_count = snapshot.message_count
			input.diagnostics.label_count = snapshot.label_count
			input.diagnostics.note_count = snapshot.note_count
			input.diagnostics.text_count = snapshot.text_count
			input.diagnostics.error_count = snapshot.error_count
			input.diagnostics.budget_stopped = snapshot.budget_stopped
		}
	}
	return operand, error
}

@(private="package", require_results)
retained_resolve_declaration_internal :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report, constructing_type: bool) -> (Retained_Operand, Error) {
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return {}, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	if artifact.symbols[int(symbol) - 1].kind == .Variable {return {}, .Invalid_Kind}
	index, found, index_error := retained_declaration_index(data, symbol)
	if index_error != .None {return {}, index_error}
	if !found {return {}, .Unresolved}
	entry := data.declarations[index]
	if entry.variable {return {}, .Invalid_Value}
	switch entry.state {
	case .Resolved:
		if entry.attribute_errors && input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
		if entry.operand.mode == .Import_Name {
			if artifact.symbols[int(symbol) - 1].kind != .Constant || artifact.symbols[int(symbol) - 1].type != 0 {
				return {}, .Invalid_Value
			}
			_, target_error := retained_import_target(input.checker, entry.operand.symbol)
			if target_error != .None {return {}, .Invalid_Value}
		}
		if artifact.symbols[int(symbol) - 1].kind == .Constant && entry.operand.mode == .Builtin &&
		   (entry.operand.symbol != symbol || entry.operand.builtin == 0 ||
		    artifact.symbols[int(symbol) - 1].type != 0) {return {}, .Invalid_Value}
		if artifact.symbols[int(symbol) - 1].kind == .Constant && entry.operand.mode == .Value {
			target := entry.operand.symbol
			if target == 0 || u64(target) > u64(len(artifact.symbols)) || entry.operand.type == 0 ||
			   artifact.symbols[int(symbol) - 1].type != entry.operand.type ||
			   artifact.symbols[int(target) - 1].kind != .Procedure ||
			   artifact.symbols[int(target) - 1].type != entry.operand.type {
				return {}, .Invalid_Value
			}
		}
		if artifact.symbols[int(symbol) - 1].kind == .Constant && entry.operand.mode == .Generic_Procedure {
			target := entry.operand.symbol
			if target == 0 || u64(target) > u64(len(artifact.symbols)) || entry.operand.type != 0 ||
			   entry.operand.exact != 0 || entry.operand.builtin != 0 ||
			   artifact.symbols[int(symbol) - 1].type != 0 ||
			   artifact.symbols[int(target) - 1].kind != .Procedure || artifact.symbols[int(target) - 1].type != 0 {
				return {}, .Invalid_Value
			}
		}
		return entry.operand, .None
	case .Constructed:
		if constructing_type {
			if replay_error := retained_type_cycle_replay(input, index, report); replay_error != .None {
				return {}, replay_error
			}
		}
		if !retained_constructed_type_ready(artifact, entry.operand.type, input.description) {
			if constructing_type {return entry.operand, .None}
			return {}, retained_uncovered_node(input, report)
		}
		return retained_publish_constructed_type(input, index, report)
	case .Failed:
		if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
		if replay_error := retained_type_cycle_replay(input, index, report); replay_error != .None {
			return {}, replay_error
		}
		return entry.operand, .None
	case .Resolving: return retained_declaration_cycle(input, index, report)
	case .Unresolved:
	}
	diagnostics_before := 0
	if input.diagnostics != nil {diagnostics_before = input.diagnostics.message_count}
	file_index := -1
	for file, i in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return {}, .Invalid_Value}
		file_index = i
	}
	if file_index < 0 {return {}, retained_uncovered_node(input, report)}
	file := input.declaration_files[file_index]
	declaration_input, context_error := retained_declaration_input(input, entry, file, report)
	if context_error != .None {return {}, context_error}
	_, declaration_error := retained_check_node(declaration_input, report)
	if declaration_error != .None {return {}, declaration_error}
	type_node := syntax.Node_ID(0)
	value_node, value_error := retained_declaration_value_node(declaration_input, entry.collected, &type_node, report)
	if value_error != .None {return {}, value_error}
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
	if artifact.symbols[int(symbol) - 1].kind == .Procedure {
		signature, expression, _, signature_error := retained_prepare_entity_procedure(declaration_input, symbol, report)
		if signature_error != .None {return {}, signature_error}
		if input.diagnostics != nil && input.diagnostics.message_count != diagnostics_before {
			operand := Retained_Operand{mode = .Invalid, provenance = expression}
			data.declarations[index].operand = operand
			data.declarations[index].state = .Failed
			return operand, .None
		}
		existing := artifact.symbols[int(symbol) - 1].type
		if existing != 0 {
			equal, equal_error := types_equal(data.artifact, existing, signature)
			if equal_error != .None {return {}, equal_error}
			if !equal {return {}, retained_uncovered_node(declaration_input, report)}
			signature = existing
		} else if type_error := artifact_assign_symbol_type(data.artifact, symbol, signature); type_error != .None {
			return {}, type_error
		}
		operand := Retained_Operand{mode = .Value, type = signature, symbol = symbol, provenance = expression}
		data.declarations[index].operand = operand
		data.declarations[index].state = .Resolved
		return operand, .None
	}
	_, value_node_error := syntax.node(declaration_input.tree, value_node)
	if value_node_error != .None {return {}, .Invalid_Value}
	distinct_node := syntax.Node_ID(0)
	nested_distinct := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	defer delete(nested_distinct)
	type_root, nominal_type, shape_error := retained_decl_type_shape(declaration_input.tree, value_node, &distinct_node, &nested_distinct)
	if shape_error != .None {return {}, shape_error}
	type_shape, type_shape_error := syntax.node(declaration_input.tree, type_root)
	if type_shape_error != .None {return {}, .Invalid_Value}
	group_node, group_shape, group_shape_error := retained_builtin_unparen(declaration_input.tree, value_node)
	if group_shape_error != .None {return {}, group_shape_error}
	if type_node == 0 && group_shape.kind == .Procedure_Group &&
	   artifact.symbols[int(symbol) - 1].kind == .Constant {
		if attribute_error := retained_generic_group_attributes(declaration_input, entry.collected.declaration, report); attribute_error != .None {
			return {}, attribute_error
		}
		declaration_input.node = group_node
		operand, group_error := retained_generic_group(declaration_input, report)
		if group_error != .None {return {}, group_error}
		data.declarations[index].operand = operand
		data.declarations[index].state = .Resolved if operand.mode == .Procedure_Group else .Failed
		return operand, .None
	}
	if type_node == 0 && (type_shape.kind == .Struct_Type || type_shape.kind == .Union_Type) &&
	   artifact.symbols[int(symbol) - 1].kind == .Constant {
		record, recognized, record_error := retained_generic_record_declaration(declaration_input, symbol, report)
		if record_error != .None {return {}, record_error}
		if recognized {
			delete(record.parameters)
			if input.diagnostics != nil && input.diagnostics.message_count != diagnostics_before {
				operand := Retained_Operand{mode = .Invalid}
				data.declarations[index].operand = operand
				data.declarations[index].state = .Failed
				return operand, .None
			}
			operand := Retained_Operand{mode = .Generic_Record, symbol = symbol, generic_record_owner = symbol}
			data.declarations[index].operand = operand
			data.declarations[index].state = .Resolved
			return operand, .None
		}
	}
	if type_node == 0 && type_shape.kind == .Enum_Type &&
	   artifact.symbols[int(symbol) - 1].kind == .Constant {
		return retained_resolve_named_enum_declaration(declaration_input, index, type_root, report)
	}
	if type_node == 0 && artifact.symbols[int(symbol) - 1].kind == .Constant &&
	   (nominal_type || retained_type_constructor(type_shape.kind)) {
		return retained_resolve_constructed_type_declaration(declaration_input, index, type_root, value_node, distinct_node, nested_distinct[:], nominal_type, report, constructing_type)
	}
	destination := Type_ID(0)
	if type_node != 0 {
		declaration_input.node = type_node
		type_error: Error
		destination, type_error = retained_resolve_type(declaration_input, report)
		if type_error != .None {return {}, type_error}
		basic, basic_error := retained_underlying_basic(data.artifact, destination)
		if basic_error == .Invalid_Kind {
			base, base_error := retained_underlying_type(data.artifact, destination)
			if base_error != .None {return {}, base_error}
			info, info_error := type_info(data.artifact, base)
			if info_error != .None {return {}, info_error}
			if info.kind != .Array && info.kind != .SIMD {return {}, retained_uncovered_node(declaration_input, report)}
		} else {
			if basic_error != .None {return {}, basic_error}
			if basic.untyped != .Invalid || basic.typed == .Invalid {
				return {}, retained_uncovered_node(declaration_input, report)
			}
			_, destination_error := retained_exact_destination(declaration_input.description, basic.typed)
			if destination_error == .Invalid_Kind {return {}, retained_uncovered_node(declaration_input, report)}
			if destination_error != .None {return {}, destination_error}
		}
		declaration_input.expected_type = destination
	}
	declaration_input.node = value_node
	operand: Retained_Operand
	expression_error: Error
	if group_shape.kind == .Identifier_Expression {
		identifier_input := declaration_input
		identifier_input.node = group_node
		operand, expression_error = retained_expr_identifier_internal(identifier_input, report, true, type_node == 0)
		if expression_error == .None {
			value, value_error := syntax.node(declaration_input.tree, value_node)
			if value_error != .None {return {}, .Invalid_Value}
			operand.provenance = {value_node, value.span}
		}
	} else if group_shape.kind == .Selector_Expression {
		selector_input := declaration_input
		selector_input.node = group_node
		operand, expression_error = retained_expr_selector_internal(selector_input, report, type_node == 0)
		if expression_error == .None {
			value, value_error := syntax.node(declaration_input.tree, value_node)
			if value_error != .None {return {}, .Invalid_Value}
			operand.provenance = {value_node, value.span}
		}
	} else {
		operand, expression_error = check_retained_expression(declaration_input, report)
	}
	if expression_error != .None {return {}, expression_error}
	if data.declarations[index].state == .Failed {
		return data.declarations[index].operand, .None
	}
	if entry.declaring_scope != entry.file_scope && type_node == 0 && operand.mode == .Value {
		proven, proof_error := retained_body_procedure_proven(declaration_input, data.declarations[index], operand)
		if proof_error != .None {return {}, proof_error}
		if proven {
			if artifact.symbols[int(symbol) - 1].kind != .Constant {return {}, .Invalid_Kind}
			if type_error := artifact_assign_symbol_type(data.artifact, symbol, operand.type); type_error != .None {
				return {}, type_error
			}
			if kind_error := artifact_assign_symbol_kind(data.artifact, symbol, .Procedure); kind_error != .None {
				return {}, kind_error
			}
			operand.symbol = symbol
			data.declarations[index].operand = operand
			data.declarations[index].state = .Resolved
			return operand, .None
		}
	}
	if artifact.symbols[int(symbol) - 1].kind == .Procedure {
		return {}, retained_uncovered_node(declaration_input, report)
	}
	if operand.mode == .Type {
		return retained_resolve_type_alias_declaration(declaration_input, index, operand, report)
	}
	if type_node == 0 && (operand.mode == .Procedure_Group || operand.mode == .Builtin ||
	   entry.declaring_scope == entry.file_scope &&
	   (operand.mode == .Value || operand.mode == .Import_Name ||
	    operand.mode == .Generic_Procedure)) {
		return retained_resolve_alias_declaration(declaration_input, index, operand, report)
	}
	if operand.mode != .Constant {
		return {}, retained_uncovered_node(declaration_input, report)
	}
	if operand.type == 0 || u64(operand.type) > u64(len(artifact.types)) ||
	   operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
		return {}, .Invalid_Value
	}
	if destination != 0 {
		base, base_error := retained_underlying_type(data.artifact, destination)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		_, scalar_error := retained_underlying_basic(data.artifact, operand.type)
		if scalar_error != .None && scalar_error != .Invalid_Kind {return {}, scalar_error}
		if (info.kind == .Array || info.kind == .SIMD) && scalar_error == .None {
			path: [65]Type_ID
			if !retained_type_proven(artifact, destination, &path, 0) {
				return {}, retained_uncovered_node(declaration_input, report)
			}
			assigned, assignment_error := retained_check_assignment(declaration_input, operand, destination, "constant declaration", true, report)
			if assignment_error != .None {return {}, assignment_error}
			if assigned.mode != .Constant {return {}, retained_uncovered_node(declaration_input, report)}
			operand = assigned
			operand.type = destination
		} else {
			converted, conversion_error := retained_convert_to_typed(declaration_input, operand, destination)
			if conversion_error == .Overflow {
				decl_node, decl_error := syntax.node(declaration_input.tree, entry.collected.declaration)
				if decl_error != .None {return {}, .Invalid_Value}
				if decl_node.parent != 0 {
					parent_node, parent_error := syntax.node(declaration_input.tree, decl_node.parent)
					if parent_error != .None {return {}, .Invalid_Value}
					if parent_node.kind == .Attributed_Declaration {
						declaration_input.node = decl_node.parent
						return {}, retained_uncovered_node(declaration_input, report)
					}
				}
				invalid, overflow_error := retained_decl_integer_overflow(declaration_input, operand, destination, report)
				if overflow_error != .None {return {}, overflow_error}
				data.declarations[index].operand = invalid
				data.declarations[index].state = .Failed
				return invalid, .None
			}
			if conversion_error == .Invalid_Kind || conversion_error == .Invalid_Value || conversion_error == .Truncates {
				return {}, retained_uncovered_node(declaration_input, report)
			}
			if conversion_error != .None {return {}, conversion_error}
			assigned, assignment_error := retained_check_assignment(declaration_input, converted, destination, "constant declaration", false, report)
			if assignment_error != .None {return {}, assignment_error}
			if assigned.mode != .Constant {return {}, retained_uncovered_node(declaration_input, report)}
			equal, equal_error := types_equal(data.artifact, assigned.type, destination)
			if equal_error != .None {return {}, equal_error}
			if !equal {return {}, retained_uncovered_node(declaration_input, report)}
			operand = assigned
			operand.type = destination
		}
	}
	declaration_node, declaration_node_error := syntax.node(declaration_input.tree, entry.collected.declaration)
	if declaration_node_error != .None {return {}, .Invalid_Value}
	if declaration_node.parent != 0 {
		parent_node, parent_node_error := syntax.node(declaration_input.tree, declaration_node.parent)
		if parent_node_error != .None {return {}, .Invalid_Value}
		if parent_node.kind == .Attributed_Declaration {
			attribute_input := declaration_input
			attribute_input.node = declaration_node.parent
			if declaration_node.kind != .Value_Declaration {return {}, retained_uncovered_node(attribute_input, report)}
			view, view_error := source.view(declaration_input.snapshot)
			if view_error != .None {return {}, .Invalid_Value}
			file_private := false
			_, only_private, private_error := private_declaration(declaration_input.tree, declaration_node.parent, view.text, declaration_input.text_reader, &file_private)
			if private_error != .None {return {}, private_error}
			if !only_private {
				part, part_error := syntax.first_child(declaration_input.tree, entry.collected.declaration)
				if part_error != .None {return {}, .Invalid_Value}
				name_count := 0
				for part != 0 {
					part_node, part_node_error := syntax.node(declaration_input.tree, part)
					if part_node_error != .None {return {}, .Invalid_Value}
					if part_node.kind == .Name {name_count += 1}
					part, part_error = syntax.next_sibling(declaration_input.tree, part)
					if part_error != .None {return {}, .Invalid_Value}
				}
				if name_count != 1 {return {}, retained_uncovered_node(attribute_input, report)}
				attributes_valid, attribute_error := retained_check_constant_attributes(attribute_input, report)
				if attribute_error != .None {return {}, attribute_error}
				data.declarations[index].attribute_errors = !attributes_valid
			}
		}
	}
	type_error := artifact_assign_symbol_type(data.artifact, symbol, operand.type)
	if type_error != .None {return {}, type_error}
	operand.symbol = symbol
	data.declarations[index].operand = operand
	data.declarations[index].state = .Resolved
	if input.conditional_lookup_guard {
		data.declarations[index].conditional_epoch = input.conditional_epoch
		data.declarations[index].conditional_clean =
			input.diagnostics == nil || input.diagnostics.message_count == diagnostics_before
	}
	return operand, .None
}
