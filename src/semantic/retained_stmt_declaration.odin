package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_stmt_blank_declaration :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, statement_error := syntax.node(input.tree, input.node)
	if statement_error != .None {return .Invalid_Value}
	notes := [1]string{"\tSuggestion: Try changing the declaration (:=) to an assignment (=)"}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = node.span,
		message = "No new declarations on the left hand side", notes = notes[:],
	})
}

@(private="package", require_results)
retained_stmt_inferred_type_supported :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return false, data_error}
	path: [65]Type_ID
	if !retained_type_proven(data, type, &path, 0) {return false, .None}
	base, base_error := retained_underlying_type(artifact, type)
	if base_error != .None {return false, base_error}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return false, info_error}
	if info.kind == .Tuple {return false, .None}
	if info.kind == .Union {
		for member in data.symbols {
			if member.scope == info.members {return true, .None}
		}
		return false, .None
	}
	return true, .None
}

@(private="package", require_results)
retained_stmt_storage_name_check :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, name: string, storage: Retained_Local_Storage, allow_blank := false) -> Error {
	if name == "_" && (storage.is_static || storage.readonly || storage.thread_local != .None) {
		if !allow_blank {return retained_uncovered_node(input, report)}
		message := "Only global or @(static) variables can have @(rodata) applied"
		if storage.is_static {
			message = "The 'static' attribute is not allowed to be applied to '_'"
		} else if !storage.readonly && storage.thread_local != .None {
			message = "The 'thread_local' attribute is not allowed to be applied to '_'"
		}
		return retained_stmt_attribute_error(input, report, {span.file, span.start, span.start}, message)
	}
	if storage.in_defer && storage.is_static {
		return retained_stmt_attribute_error(input, report, {span.file, span.start, span.start}, "'static' variables cannot be declared within a defer statement")
	}
	if storage.readonly && !storage.is_static {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM070", severity = .Error, primary = {span.file, span.start, span.start},
			message = "Only global or @(static) variables can have @(rodata) applied",
		})
	}
	if storage.in_defer && storage.thread_local != .None {
		return retained_stmt_attribute_error(input, report, {span.file, span.start, span.start}, "'thread_local' variables cannot be declared within a defer statement")
	}
	if storage.is_static && storage.thread_local != .None {
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM070", severity = .Error, primary = {span.file, span.start, span.start},
			message = "The 'static' attribute is not needed if 'thread_local' is applied",
		})
	}
	return .None
}

@(private="package", require_results)
retained_stmt_storage_initializer_check :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, storage: Retained_Local_Storage, operand: Retained_Operand, arity_mismatch := false) -> Error {
	if !storage.is_static && storage.thread_local == .None {return .None}
	if storage.in_defer && (storage.is_static || storage.thread_local != .None) ||
	   storage.readonly && !storage.is_static || storage.is_static && storage.thread_local != .None {
		return .None
	}
	if !arity_mismatch && operand.mode == .Constant {return .None}
	nonconstant := arity_mismatch
	if !nonconstant {
		known, known_error := retained_operand_nonconstant(input, operand, input.node)
		if known_error != .None {return known_error}
		nonconstant = known
	}
	data := (^Retained_Checker_Data)(input.checker)
	if !nonconstant && operand.type != 0 {
		basic, basic_error := retained_underlying_basic(data.artifact, operand.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return basic_error}
		if basic_error == .None && basic.untyped == .Nil {nonconstant = true}
	}
	if !nonconstant || input.diagnostics == nil {return retained_uncovered_node(input, report)}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM070", severity = .Error, primary = {span.file, span.start, span.start},
		message = "A static variable declaration with a default value must be constant",
	})
}

@(private="package")
retained_stmt_declaration :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	return retained_stmt_declaration_storage(input, report, {})
}

@(private="package")
retained_stmt_declaration_storage :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, storage: Retained_Local_Storage) -> Error {
	constant, constant_error := retained_body_constant_statement(input, input.node)
	if constant_error != .None {return constant_error}
	if constant {return .None}
	known, known_error := retained_block_local_options_known(input)
	if known_error != .None {return known_error}
	if !known {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	scope := artifact.scopes[int(input.scope) - 1]
	if scope.kind != .Procedure && scope.kind != .Block && scope.kind != .Nested {
		return retained_uncovered_node(input, report)
	}

	names, error := syntax.first_child(input.tree, input.node)
	if error != .None || names == 0 {return .Invalid_Value}
	names_node, names_error := syntax.node(input.tree, names)
	if names_error != .None {return .Invalid_Value}
	if names_node.kind != .Name_List {return retained_uncovered_node(input, report)}
	name_node_id, name_error := syntax.first_child(input.tree, names)
	if name_error != .None || name_node_id == 0 {return .Invalid_Value}
	next, next_error := syntax.next_sibling(input.tree, name_node_id)
	if next_error != .None {return .Invalid_Value}
	if next != 0 {return retained_stmt_multi_declaration(input, report, names, storage)}
	name_node, node_error := syntax.node(input.tree, name_node_id)
	if node_error != .None {return .Invalid_Value}
	if name_node.kind != .Name {return retained_uncovered_node(input, report)}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {return .Invalid_Value}
	name := view.text[int(name_node.span.start):int(name_node.span.end)]
	if name == "" {return .Invalid_Value}
	if name == "_" && storage.attribute_findings {return retained_uncovered_node(input, report)}
	effective_storage := storage
	if name == "_" {effective_storage = {}}
	if storage_error := retained_stmt_storage_name_check(input, report, name_node.span, name, effective_storage); storage_error != .None {
		return storage_error
	}
	result_shadow := false
	if name != "_" {
		if scope_member(artifact, input.scope, name, false) != 0 {
			return retained_uncovered_node(input, report)
		}
		using_field, using_error := retained_body_parameter_using_field(input, name)
		if using_error != .None {return using_error}
		if using_field != 0 {return retained_uncovered_node(input, report)}
		for edge in artifact.usings {
			if edge.scope == input.scope {return retained_uncovered_node(input, report)}
		}
		if input.enclosing_procedure != 0 && scope.parent != 0 &&
		   artifact.scopes[int(scope.parent) - 1].kind == .Procedure {
			signature := artifact.types[int(input.enclosing_procedure) - 1]
			for result in artifact.symbols {
				if result.scope != signature.results || member_name(artifact, result) != name {continue}
				if input.diagnostics == nil {return retained_uncovered_node(input, report)}
				prefix, suffix := "Direct shadowing of the named return value '", "' in this scope"
				if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
				message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
				if message == nil {return .Allocation_Failed}
				at := copy(message, prefix)
				at += copy(message[at:], name)
				at += copy(message[at:], suffix)
				labels := [1]diagnostic.Label{{result.span, ""}}
				record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM030", severity = .Error,
					primary = {name_node.span.file, name_node.span.start, name_node.span.start},
					message = string(message[:at]), labels = labels[:],
				})
				delete(message, input.scratch)
				if record_error != .None {return record_error}
				result_shadow = true
				break
			}
		}
	}

	colon, colon_error := syntax.next_sibling(input.tree, names)
	if colon_error != .None || colon == 0 {return .Invalid_Value}
	colon_node, colon_node_error := syntax.node(input.tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator ||
	   u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return .Invalid_Value}
	colon_token, colon_token_error := syntax.token(input.tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon {return .Invalid_Value}
	part, part_error := syntax.next_sibling(input.tree, colon)
	if part_error != .None || part == 0 {return .Invalid_Value}
	part_node, part_node_error := syntax.node(input.tree, part)
	if part_node_error != .None {return .Invalid_Value}
	type_node := syntax.Node_ID(0)
	if part_node.kind != .Operator {
		type_node = part
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return .Invalid_Value}
		if part == 0 {
			if name == "_" {
				if blank_error := retained_stmt_blank_declaration(input, report); blank_error != .None {return blank_error}
			}
			nested := input
			nested.node, nested.expected_type = type_node, 0
			type, type_error := retained_resolve_type(nested, report)
			if type_error != .None {return type_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, type, &path, 0) {return retained_uncovered_node(nested, report)}
			if name == "_" || result_shadow {return .None}
			symbol, symbol_error := artifact_symbol(data.artifact, name, input.scope, .Variable, type, false, name_node.span)
			if symbol_error != .None {return symbol_error}
			if storage_error := retained_stmt_record_local_storage(input, symbol, effective_storage); storage_error != .None {
				return storage_error
			}
			return retained_register_lexical_operand(input.checker, symbol, .Variable)
		}
		part_node, part_node_error = syntax.node(input.tree, part)
		if part_node_error != .None {return .Invalid_Value}
	}
	if part_node.kind != .Operator || u64(part_node.tokens.end) != u64(part_node.tokens.start) + 1 {
		return retained_uncovered_node(input, report)
	}
	operator, operator_error := syntax.token(input.tree, part_node.tokens.start)
	if operator_error != .None {return .Invalid_Value}
	if operator.kind != .Assign {return retained_uncovered_node(input, report)}
	list, list_error := syntax.next_sibling(input.tree, part)
	if list_error != .None || list == 0 {return .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	if list_node_error != .None {return .Invalid_Value}
	if list_node.kind != .Expression_List {return retained_uncovered_node(input, report)}
	next, next_error = syntax.next_sibling(input.tree, list)
	if next_error != .None || next != 0 {return .Invalid_Value}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	next, next_error = syntax.next_sibling(input.tree, expression)
	if next_error != .None {return .Invalid_Value}
	if next != 0 {return retained_uncovered_node(input, report)}
	if name == "_" {
		if blank_error := retained_stmt_blank_declaration(input, report); blank_error != .None {return blank_error}
	}

	nested := input
	nested.expected_type = 0
	destination := Type_ID(0)
	nonbasic_destination := false
	if type_node != 0 {
		nested.node = type_node
		type_error: Error
		destination, type_error = retained_resolve_type(nested, report)
		if type_error != .None {return type_error}
		basic, basic_error := retained_underlying_basic(data.artifact, destination)
		if basic_error == .Invalid_Kind {
			path: [65]Type_ID
			if !retained_type_proven(artifact, destination, &path, 0) {
				return retained_uncovered_node(nested, report)
			}
			nonbasic_destination = true
		} else {
			if basic_error != .None {return basic_error}
			if basic.typed == .Invalid || basic.untyped != .Invalid {
				return retained_uncovered_node(nested, report)
			}
		}
		nested.expected_type = destination
	}
	nested.node = expression
	before_expression := 0
	if input.diagnostics != nil {before_expression = input.diagnostics.message_count}
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return check_error}
	if nonbasic_destination && (operand.diverges ||
	   input.diagnostics != nil && input.diagnostics.message_count != before_expression) {
		return retained_uncovered_node(nested, report)
	}
	if operand.mode == .Optional_Ok {
		is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, operand)
		if tuple_error != .None {return tuple_error}
		if is_tuple {return retained_uncovered_node(nested, report)}
		_, _, split_error := retained_optional_split(input.checker, input.tree, operand)
		if split_error == .Uncovered_Construct {return retained_uncovered_node(nested, report)}
		if split_error != .None {return split_error}
		origin, _, origin_error := retained_builtin_unparen(input.tree, expression)
		if origin_error != .None {return origin_error}
		operand.mode, operand.nonconstant_origin = .Value, origin
	}
	if operand.mode == .Map_Index || operand.mode == .Optional_Ok_Pointer {
		return retained_uncovered_node(nested, report)
	}
	assigned := operand
	uninitialized := false
	if operand.type != 0 {
		operand_basic, operand_basic_error := retained_basic_info(data.artifact, operand.type)
		if operand_basic_error != .None && operand_basic_error != .Invalid_Kind {return operand_basic_error}
		uninitialized = operand_basic_error == .None && operand_basic.untyped == .Uninit
	}
	if uninitialized {
		if operand.mode != .Value || operand.exact != 0 || destination == 0 || name == "_" || effective_storage.is_static ||
		   effective_storage.thread_local != .None || effective_storage.readonly {
			return retained_uncovered_node(nested, report)
		}
		assigned.type = destination
	} else {
		assignment_error: Error
		assigned, assignment_error = retained_check_assignment(nested, operand, destination, "variable declaration", false, report)
		if assignment_error != .None {return assignment_error}
	}
	if assigned.mode == .Invalid {return retained_uncovered_node(nested, report)}
	if storage_error := retained_stmt_storage_initializer_check(nested, report, name_node.span, effective_storage, operand); storage_error != .None {
		return storage_error
	}
	if name == "_" || result_shadow {return .None}
	type := destination if destination != 0 else assigned.type
	if type == 0 {return .Invalid_Type}
	basic, basic_error := retained_underlying_basic(data.artifact, type)
	if destination == 0 {
		if basic_error != .None && basic_error != .Invalid_Kind {return basic_error}
		if basic_error == .Invalid_Kind &&
		   assigned.mode != .Value && assigned.mode != .Variable && assigned.mode != .Context && assigned.mode != .Constant {
			return retained_uncovered_node(nested, report)
		}
		supported, support_error := retained_stmt_inferred_type_supported(data.artifact, type)
		if support_error != .None {return support_error}
		if !supported {return retained_uncovered_node(nested, report)}
	} else if basic_error == .Invalid_Kind && nonbasic_destination {
		if assigned.mode != .Value && assigned.mode != .Variable &&
		   assigned.mode != .Constant && assigned.mode != .Context {
			return retained_uncovered_node(nested, report)
		}
	} else if basic_error == .Invalid_Kind {
		return retained_uncovered_node(nested, report)
	} else {
		if basic_error != .None {return basic_error}
		if basic.typed == .Invalid || basic.untyped != .Invalid {return retained_uncovered_node(nested, report)}
	}
	symbol, symbol_error := artifact_symbol(data.artifact, name, input.scope, .Variable, type, false, name_node.span)
	if symbol_error != .None {return symbol_error}
	if storage_error := retained_stmt_record_local_storage(input, symbol, effective_storage); storage_error != .None {
		return storage_error
	}
	return retained_register_lexical_operand(input.checker, symbol, .Variable)
}

@(private="package")
Retained_Multi_Declaration_Binding :: struct {
	name: string,
	span: source.Span,
	type: Type_ID,
}

@(private="package", require_results)
retained_stmt_multi_declaration :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, names: syntax.Node_ID, storage: Retained_Local_Storage) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	bindings := make([dynamic]Retained_Multi_Declaration_Binding, 0, 0, input.scratch)
	defer delete(bindings)
	nonblank := false
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None || name == 0 {return .Invalid_Value}
	for name != 0 {
		node, node_error := syntax.node(input.tree, name)
		if node_error != .None || node.kind != .Name || node.span.end < node.span.start ||
		   node.span.end > u64(len(view.text)) {return .Invalid_Value}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		if spelling == "" {return .Invalid_Value}
		if spelling != "_" {
			nonblank = true
			if scope_member(artifact, input.scope, spelling, false) != 0 {
				return retained_uncovered_node(input, report)
			}
			using_field, using_error := retained_body_parameter_using_field(input, spelling)
			if using_error != .None {return using_error}
			if using_field != 0 {return retained_uncovered_node(input, report)}
			for previous in bindings {
				if previous.name == spelling {return retained_uncovered_node(input, report)}
			}
			if input.enclosing_procedure != 0 {
				signature := artifact.types[int(input.enclosing_procedure) - 1]
				if scope_member(artifact, signature.results, spelling, false) != 0 {
					return retained_uncovered_node(input, report)
				}
			}
		}
		if append(&bindings, Retained_Multi_Declaration_Binding{name = spelling, span = node.span}) != 1 {
			return .Allocation_Failed
		}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	if !nonblank {
		if storage.attribute_findings {return retained_uncovered_node(input, report)}
		if blank_error := retained_stmt_blank_declaration(input, report); blank_error != .None {return blank_error}
	}
	for binding, index in bindings {
		if !nonblank && index == 0 {continue}
		if storage_error := retained_stmt_storage_name_check(input, report, binding.span, binding.name, storage, true); storage_error != .None {
			return storage_error
		}
	}
	for edge in artifact.usings {
		if edge.scope == input.scope {return retained_uncovered_node(input, report)}
	}
	colon, colon_error := syntax.next_sibling(input.tree, names)
	if colon_error != .None || colon == 0 {return .Invalid_Value}
	colon_node, colon_node_error := syntax.node(input.tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator || colon_node.tokens.end != colon_node.tokens.start + 1 {
		return .Invalid_Value
	}
	colon_token, colon_token_error := syntax.token(input.tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon {return .Invalid_Value}
	operator, operator_error := syntax.next_sibling(input.tree, colon)
	if operator_error != .None || operator == 0 {return .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	if operator_node_error != .None {return .Invalid_Value}
	nested := input
	nested.expected_type = 0
	destination := Type_ID(0)
	if operator_node.kind != .Operator {
		nested.node = operator
		type_error: Error
		destination, type_error = retained_resolve_type(nested, report)
		if type_error != .None {return type_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, destination, &path, 0) {return retained_uncovered_node(nested, report)}
		operator, operator_error = syntax.next_sibling(input.tree, operator)
		if operator_error != .None {return .Invalid_Value}
		if operator == 0 {
			for &binding in bindings {binding.type = destination}
			return retained_stmt_bind_multi(input, bindings[:], storage)
		}
		operator_node, operator_node_error = syntax.node(input.tree, operator)
		if operator_node_error != .None {return .Invalid_Value}
	}
	if operator_node.kind != .Operator || operator_node.tokens.end != operator_node.tokens.start + 1 {
		return retained_uncovered_node(input, report)
	}
	operator_token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	if token_error != .None {return .Invalid_Value}
	if operator_token.kind != .Assign {return retained_uncovered_node(input, report)}
	list, list_error := syntax.next_sibling(input.tree, operator)
	if list_error != .None || list == 0 {return .Invalid_Value}
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if list_node_error != .None || after_error != .None || after != 0 {return .Invalid_Value}
	if list_node.kind != .Expression_List {return retained_uncovered_node(input, report)}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None || expression == 0 {return .Invalid_Value}
	after, after_error = syntax.next_sibling(input.tree, expression)
	if after_error != .None {return .Invalid_Value}
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	nested.expected_type = 0
	if after == 0 {
		nested.node = expression
		before := input.diagnostics.message_count
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return check_error}
		if operand.mode != .Value && operand.mode != .Optional_Ok || operand.diverges || input.diagnostics.message_count != before {
			return retained_uncovered_node(nested, report)
		}
		optional := operand.mode == .Optional_Ok
		count := 2
		success, failure := Type_ID(0), Type_ID(0)
		if optional {
			is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, operand)
			if tuple_error != .None {return tuple_error}
			if is_tuple {return retained_uncovered_node(nested, report)}
			split_error: Error
			success, failure, split_error = retained_optional_split(input.checker, input.tree, operand)
			if split_error == .Uncovered_Construct {return retained_uncovered_node(nested, report)}
			if split_error != .None {return split_error}
		} else {
			count_error: Error
			count, count_error = tuple_count(data.artifact, operand.type)
			if count_error == .Invalid_Kind {return retained_uncovered_node(nested, report)}
			if count_error != .None {return count_error}
		}
		if count != len(bindings) {return retained_uncovered_node(input, report)}
		for &binding, index in bindings {
			element := success if index == 0 else failure
			if !optional {
				element_error: Error
				element, element_error = tuple_element(data.artifact, operand.type, index)
				if element_error != .None {return element_error}
			}
			if destination == 0 {
				supported, support_error := retained_stmt_inferred_type_supported(data.artifact, element)
				if support_error != .None {return support_error}
				if !supported {return retained_uncovered_node(nested, report)}
				binding.type = element
			} else {
				value := operand
				value.mode, value.type, value.exact, value.symbol, value.builtin = .Value, element, 0, 0, 0
				before_assignment := input.diagnostics.message_count
				assigned, assignment_error := retained_check_assignment(nested, value, destination, "variable declaration", false, report)
				if assignment_error != .None {return assignment_error}
				if assigned.mode == .Invalid || input.diagnostics.message_count != before_assignment {
					return retained_uncovered_node(nested, report)
				}
				binding.type = destination
			}
			if binding.name != "_" {
				if storage_error := retained_stmt_storage_initializer_check(nested, report, binding.span, storage, operand, true); storage_error != .None {
					return storage_error
				}
			}
		}
	} else {
		operands := make([dynamic]Retained_Operand, 0, 0, input.scratch)
		defer delete(operands)
		nodes := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
		defer delete(nodes)
		for expression != 0 {
			if len(operands) >= len(bindings) {return retained_uncovered_node(input, report)}
			nested.node, nested.expected_type = expression, destination
			before := input.diagnostics.message_count
			operand, check_error := check_retained_expression(nested, report)
			if check_error != .None {return check_error}
			if operand.diverges || input.diagnostics.message_count != before {
				return retained_uncovered_node(nested, report)
			}
			if append(&operands, operand) != 1 || append(&nodes, expression) != 1 {return .Allocation_Failed}
			expression, expression_error = syntax.next_sibling(input.tree, expression)
			if expression_error != .None {return .Invalid_Value}
		}
		if len(operands) != len(bindings) {return retained_uncovered_node(input, report)}
		for &binding, index in bindings {
			nested.node = nodes[index]
			before := input.diagnostics.message_count
			assigned, assignment_error := retained_check_assignment(nested, operands[index], destination, "variable declaration", false, report)
			if assignment_error != .None {return assignment_error}
			if assigned.mode == .Invalid || input.diagnostics.message_count != before {
				return retained_uncovered_node(nested, report)
			}
			_, basic_error := retained_underlying_basic(data.artifact, assigned.type)
			if basic_error != .None && basic_error != .Invalid_Kind {return basic_error}
			if basic_error == .Invalid_Kind &&
			   assigned.mode != .Value && assigned.mode != .Variable && assigned.mode != .Context && assigned.mode != .Constant {
				return retained_uncovered_node(nested, report)
			}
			type := destination if destination != 0 else assigned.type
			supported, support_error := retained_stmt_inferred_type_supported(data.artifact, type)
			if support_error != .None {return support_error}
			if !supported {return retained_uncovered_node(nested, report)}
			binding.type = type
			if binding.name != "_" {
				if storage_error := retained_stmt_storage_initializer_check(nested, report, binding.span, storage, operands[index]); storage_error != .None {
					return storage_error
				}
			}
		}
	}
	return retained_stmt_bind_multi(input, bindings[:], storage)
}

@(private="package", require_results)
retained_stmt_bind_multi :: proc(input: Retained_Check_Input, bindings: []Retained_Multi_Declaration_Binding, storage: Retained_Local_Storage) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	for binding in bindings {
		if binding.name == "_" {continue}
		symbol, symbol_error := artifact_symbol(data.artifact, binding.name, input.scope, .Variable, binding.type, false, binding.span)
		if symbol_error != .None {return symbol_error}
		if storage_error := retained_stmt_record_local_storage(input, symbol, storage); storage_error != .None {return storage_error}
		if register_error := retained_register_lexical_operand(input.checker, symbol, .Variable); register_error != .None {
			return register_error
		}
	}
	return .None
}
