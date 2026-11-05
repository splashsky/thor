package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Parameter_Default :: struct {
	symbol: Symbol_ID,
	type: Type_ID,
	value: Constant_ID,
	compound: Exact_ID,
	is_nil: bool,
	runtime: bool,
	caller_expression: bool,
	caller_target: Symbol_ID,
	caller_whole_call: bool,
}

@(private="package")
Retained_Caller_Expression_Value :: struct {
	call: syntax.Node_Ref,
	parameter: Symbol_ID,
	value: Exact_ID,
}

@(private="package", require_results)
retained_caller_expression_default_syntax :: proc(input: Retained_Check_Input, id: syntax.Node_ID) -> (bool, bool, syntax.Node_ID, Error) {
	inner, expression, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return false, false, 0, shape_error}
	directive := inner
	argument := syntax.Node_ID(0)
	valid := true
	if expression.kind == .Call_Expression {
		callee, callee_error := syntax.first_child(input.tree, inner)
		arguments, arguments_error := syntax.next_sibling(input.tree, callee)
		if callee_error != .None || arguments_error != .None || callee == 0 || arguments == 0 {
			return false, false, 0, .Invalid_Value
		}
		after, after_error := syntax.next_sibling(input.tree, arguments)
		arguments_node, arguments_node_error := syntax.node(input.tree, arguments)
		if after_error != .None || after != 0 || arguments_node_error != .None || arguments_node.kind != .Argument_List {
			return false, false, 0, .Invalid_Value
		}
		directive = callee
		argument, arguments_error = syntax.first_child(input.tree, arguments)
		if arguments_error != .None {return false, false, 0, .Invalid_Value}
		if argument != 0 {
			next, next_error := syntax.next_sibling(input.tree, argument)
			argument_node, argument_node_error := syntax.node(input.tree, argument)
			if next_error != .None || argument_node_error != .None {return false, false, 0, .Invalid_Value}
			valid = next == 0 && argument_node.kind == .Identifier_Expression
		}
	} else if expression.kind != .Basic_Directive {
		return false, false, 0, .None
	}
	directive_node, directive_error := syntax.node(input.tree, directive)
	if directive_error != .None {return false, false, 0, .Invalid_Value}
	if directive_node.kind != .Basic_Directive {return false, false, 0, .None}
	hash, hash_error := syntax.first_child(input.tree, directive)
	name, name_error := syntax.next_sibling(input.tree, hash)
	if hash_error != .None || name_error != .None || hash == 0 || name == 0 {return false, false, 0, .Invalid_Value}
	hash_node, hash_node_error := syntax.node(input.tree, hash)
	name_node, name_node_error := syntax.node(input.tree, name)
	after, after_error := syntax.next_sibling(input.tree, name)
	view, view_error := source.view(input.snapshot)
	if hash_node_error != .None || hash_node.kind != .Operator || hash_node.tokens.end != hash_node.tokens.start + 1 ||
	   name_node_error != .None || name_node.kind != .Name || after_error != .None || after != 0 ||
	   view_error != .None || source.validate_span(input.snapshot, name_node.span) != .None {
		return false, false, 0, .Invalid_Value
	}
	token, token_error := syntax.token(input.tree, hash_node.tokens.start)
	if token_error != .None || token.kind != .Hash || token.span != hash_node.span {return false, false, 0, .Invalid_Value}
	if view.text[int(name_node.span.start):int(name_node.span.end)] != "caller_expression" {
		return false, false, 0, .None
	}
	return true, valid, argument, .None
}

@(private="package", require_results)
retained_runtime_default_entity :: proc(input: Retained_Check_Input, value: Retained_Operand, report: ^Uncovered_Report) -> (bool, Error) {
	if value.mode == .Context {return true, .None}
	if value.symbol == 0 {return false, .None}
	current := input.node
	for _ in 0..<64 {
		inner, node, shape_error := retained_builtin_unparen(input.tree, current)
		if shape_error != .None {return false, shape_error}
		if node.kind == .Selector_Expression {
			child, child_error := syntax.first_child(input.tree, inner)
			if child_error != .None || child == 0 {return false, .Invalid_Value}
			current = child
			continue
		}
		if node.kind != .Identifier_Expression {return false, .None}
		view, view_error := source.view(input.snapshot)
		if view_error != .None || node.span.file != view.file || node.span.end < node.span.start ||
		   node.span.end > u64(len(view.text)) {return false, .Invalid_Value}
		lookup := input
		lookup.node = inner
		symbol, lookup_error := retained_lookup_checked(lookup, view.text[int(node.span.start):int(node.span.end)], report)
		if lookup_error == .Unresolved {return false, .None}
		if lookup_error != .None {return false, lookup_error}
		data := (^Retained_Checker_Data)(input.checker)
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return false, artifact_error}
		if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return false, .Invalid_Symbol}
		scope := artifact.symbols[int(symbol) - 1].scope
		if scope == 0 || u64(scope) > u64(len(artifact.scopes)) {return false, .Invalid_Scope}
		kind := artifact.scopes[int(scope) - 1].kind
		return kind == .Universe || kind == .Package || kind == .File, .None
	}
	return false, .None
}

@(private="package")
retained_checked_parameter_default :: proc(input: Retained_Check_Input, destination: Type_ID, report: ^Uncovered_Report, allow_caller_location := true) -> (Retained_Operand, bool, Error) {
	node, node_error := retained_check_node(input, report)
	if node_error != .None {return {}, false, node_error}
	data := (^Retained_Checker_Data)(input.checker)
	value: Retained_Operand
	handled := false
	caller_expression := false
	location_symbol := Symbol_ID(0)
	inner, expression, expression_error := retained_builtin_unparen(input.tree, input.node)
	if expression_error != .None {return {}, false, expression_error}
	matched, valid, argument, caller_error := retained_caller_expression_default_syntax(input, input.node)
	if caller_error != .None {return {}, false, caller_error}
	if matched {
		if !valid || input.signature_scope == 0 {return {}, false, retained_uncovered_node(input, report)}
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return {}, false, artifact_error}
		if u64(input.signature_scope) > u64(len(artifact.scopes)) ||
		   artifact.scopes[int(input.signature_scope) - 1].kind != .Block {return {}, false, .Invalid_Scope}
		current := input.scope
		in_signature := false
		for current != 0 && u64(current) <= u64(len(artifact.scopes)) {
			if current == input.signature_scope {in_signature = true; break}
			current = artifact.scopes[int(current) - 1].parent
		}
		if !in_signature {return {}, false, retained_uncovered_node(input, report)}
		if argument != 0 {
			name, name_error := retained_generic_syntax_identifier(input, argument)
			if name_error != .None {return {}, false, name_error}
			lookup := input
			lookup.node = argument
			symbol, lookup_error := retained_lookup_checked(lookup, name, report)
			if lookup_error == .Unresolved {return {}, false, retained_uncovered_node(lookup, report)}
			if lookup_error != .None {return {}, false, lookup_error}
			if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) ||
			   artifact.symbols[int(symbol) - 1].scope != input.signature_scope ||
			   artifact.symbols[int(symbol) - 1].kind != .Variable {
				return {}, false, retained_uncovered_node(lookup, report)
			}
		}
		type, type_error := retained_typed_basic(data.artifact, .String)
		if type_error != .None {return {}, false, type_error}
		value = {mode = .Value, type = type, provenance = {input.node, node.span}}
		handled, caller_expression = true, true
	}
	if !handled && expression.kind == .Basic_Directive {
		hash, hash_error := syntax.first_child(input.tree, inner)
		if hash_error != .None || hash == 0 {return {}, false, .Invalid_Value}
		name, name_error := syntax.next_sibling(input.tree, hash)
		if name_error != .None || name == 0 {return {}, false, .Invalid_Value}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name_node, name_node_error := syntax.node(input.tree, name)
		after, after_error := syntax.next_sibling(input.tree, name)
		view, view_error := source.view(input.snapshot)
		if hash_node_error != .None || name_node_error != .None || after_error != .None || after != 0 ||
		   view_error != .None || hash_node.kind != .Operator || name_node.kind != .Name ||
		   name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
		   name_node.span.end > u64(len(view.text)) || hash_node.tokens.end != hash_node.tokens.start + 1 {
			return {}, false, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, hash_node.tokens.start)
		if token_error != .None || token.kind != .Hash || token.span != hash_node.span {return {}, false, .Invalid_Value}
		if allow_caller_location && view.text[int(name_node.span.start):int(name_node.span.end)] == "caller_location" {
			location, location_error := retained_runtime_type(input, .Source_Code_Location)
			if location_error == .Unresolved || location_error == .Invalid_Kind {
				return {}, false, retained_uncovered_node(input, report)
			}
			if location_error != .None {return {}, false, location_error}
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, false, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, location, &path, 0) {
				return {}, false, retained_uncovered_node(input, report)
			}
			location_symbol, location_error = retained_runtime_entity(input, .Source_Code_Location)
			if location_error != .None {return {}, false, location_error}
			value = {mode = .Value, type = location, provenance = {input.node, node.span}}
			handled = true
		}
	}
	error: Error
	if !handled {value, error = check_retained_expression(input, report)}
	if error != .None {return {}, false, error}
	goal := destination
	if goal == 0 {
		if value.type == 0 {return {}, false, retained_uncovered_node(input, report)}
		basic, basic_error := retained_basic_info(data.artifact, value.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, false, basic_error}
		if basic_error == .None && (basic.untyped == .Nil || basic.untyped == .Uninit) {
			return {}, false, retained_uncovered_node(input, report)
		}
		goal, error = retained_default_type(data.artifact, value.type)
		if error != .None {return {}, false, error}
	}
	if value.mode == .Value && value.type != 0 && value.exact == 0 {
		basic, basic_error := retained_basic_info(data.artifact, value.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, false, basic_error}
		if basic_error == .None && basic.untyped == .Nil {
			nilable, nil_error := retained_nilable(data.artifact, goal)
			if nil_error == .Invalid_Kind {return {}, false, retained_uncovered_node(input, report)}
			if nil_error != .None {return {}, false, nil_error}
			if !nilable {
				return {}, false, retained_uncovered_node(input, report)
			}
			value.type = goal
			return value, true, .None
		}
	}
	if value.mode != .Constant && value.type != 0 {
		if !allow_caller_location && value.mode == .Context && expression.kind == .Identifier_Expression {
			return {}, false, retained_uncovered_node(input, report)
		}
		if location_symbol == 0 && !caller_expression {
			allowed, allowed_error := retained_runtime_default_entity(input, value, report)
			if allowed_error != .None {return {}, false, allowed_error}
			if !allowed {return {}, false, retained_uncovered_node(input, report)}
		}
		if location_symbol != 0 {
			equal, equal_error := types_equal(data.artifact, value.type, goal)
			if equal_error != .None {return {}, false, equal_error}
			if !equal {return {}, false, retained_uncovered_node(input, report)}
		}
		basic, basic_error := retained_basic_info(data.artifact, value.type)
		if basic_error != .None && basic_error != .Invalid_Kind {return {}, false, basic_error}
		if basic_error == .None && basic.untyped != .Invalid {
			return {}, false, retained_uncovered_node(input, report)
		}
		is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, value)
		if tuple_error != .None {return {}, false, tuple_error}
		if is_tuple {return {}, false, retained_uncovered_node(input, report)}
		assignable, assign_error := retained_is_assignable_to(input, value, goal, true)
		if assign_error == .Invalid_Kind {return {}, false, retained_uncovered_node(input, report)}
		if assign_error != .None {return {}, false, assign_error}
		if !assignable {return {}, false, retained_uncovered_node(input, report)}
		if location_symbol != 0 && input.retention_owner != 0 {
			if dependency_error := artifact_record_retention_dependency(data.artifact, {
				owner = input.retention_owner, symbol = location_symbol, reason = .Runtime_Support, span = expression.span,
			}); dependency_error != .None {return {}, false, dependency_error}
		}
		value.type = goal
		return value, false, .None
	}
	if value.mode != .Constant || value.type == 0 || value.exact == 0 ||
	   u64(value.exact) > u64(len(data.values)) {return {}, false, retained_uncovered_node(input, report)}
	basic, basic_error := retained_basic_info(data.artifact, value.type)
	if basic_error != .None && basic_error != .Invalid_Kind {return {}, false, basic_error}
	if basic_error == .None && basic.untyped != .Invalid {
		value, error = retained_convert_to_typed(input, value, goal)
		if error == .Invalid_Kind || error == .Invalid_Value || error == .Overflow || error == .Truncates {
			return {}, false, retained_uncovered_node(input, report)
		}
		if error != .None {return {}, false, error}
	}
	equal, equal_error := types_equal(data.artifact, value.type, goal)
	if equal_error != .None {return {}, false, equal_error}
	if !equal || value.exact == 0 || u64(value.exact) > u64(len(data.values)) {
		return {}, false, retained_uncovered_node(input, report)
	}
	value.type = goal
	exact := data.values[int(value.exact) - 1].value
	if exact.kind != .Integer && exact.kind != .Bool && exact.kind != .String && exact.kind != .Compound {
		return {}, false, retained_uncovered_node(input, report)
	}
	return value, false, .None
}

@(private="package")
retained_record_parameter_default :: proc(input: Retained_Check_Input, symbol: Symbol_ID, value: Retained_Operand, is_nil: bool, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return .Invalid_Value}
	if is_nil {
		if value.mode != .Value || value.exact != 0 {return .Invalid_Value}
	} else if value.mode == .Constant && (value.exact == 0 || u64(value.exact) > u64(len(data.values))) {
		return .Invalid_Value
	}
	runtime := !is_nil && value.mode != .Constant
	entry := artifact.symbols[int(symbol) - 1]
	if entry.kind != .Variable || entry.type != value.type {return .Invalid_Value}
	if is_nil {
		nilable, nil_error := retained_nilable(data.artifact, entry.type)
		if nil_error != .None {return nil_error}
		if !nilable {return .Invalid_Type}
	}
	_, _, found, default_error := parameter_default_value(data.artifact, symbol)
	if default_error != .None {return default_error}
	if found {return .Invalid_Value}
	node, node_error := retained_check_node(input, report)
	if node_error != .None {return node_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.file != view.file || node.span.end < node.span.start ||
	   node.span.end > u64(len(view.text)) {return .Invalid_Value}
	written := view.text[int(node.span.start):int(node.span.end)]
	caller_expression, caller_valid, argument, caller_error := retained_caller_expression_default_syntax(input, input.node)
	if caller_error != .None {return caller_error}
	if caller_expression && !runtime {return .Invalid_Value}
	caller_target := Symbol_ID(0)
	caller_whole_call := false
	if caller_expression && caller_valid {
		if argument != 0 {
			name, name_error := retained_generic_syntax_identifier(input, argument)
			if name_error != .None {return name_error}
			lookup := input
			lookup.node = argument
			caller_target, caller_error = retained_lookup_checked(lookup, name, report)
			if caller_error == .Unresolved {return retained_uncovered_node(lookup, report)}
			if caller_error != .None {return caller_error}
			if caller_target == 0 || u64(caller_target) > u64(len(artifact.symbols)) ||
			   artifact.symbols[int(caller_target) - 1].scope != entry.scope ||
			   artifact.symbols[int(caller_target) - 1].kind != .Variable ||
			   caller_target >= symbol {return retained_uncovered_node(lookup, report)}
		} else {
			_, expression, expression_error := retained_builtin_unparen(input.tree, input.node)
			if expression_error != .None {return expression_error}
			caller_whole_call = expression.kind == .Basic_Directive
		}
	}
	if len(data.parameter_defaults) == max(int) {return .Too_Large}
	if data.parameter_defaults == nil {
		items, allocation_error := make([dynamic]Retained_Parameter_Default, 0, 4, data.allocator)
		if allocation_error != nil {delete(items); return .Allocation_Failed}
		data.parameter_defaults = items
	}
	if reserve(&data.parameter_defaults, len(data.parameter_defaults) + 1) != nil {return .Allocation_Failed}
	constant: Constant_ID
	compound: Exact_ID
	if is_nil {
		default_error = artifact_param_default(data.artifact, symbol, 0, written)
		if default_error == .None {artifact.defaults[len(artifact.defaults) - 1].is_nil = true}
	} else if runtime {
		default_error = artifact_param_default(data.artifact, symbol, 0, written)
	} else {
		exact := data.values[int(value.exact) - 1].value
		#partial switch exact.kind {
		case .Integer: constant, default_error = artifact_constant_integer(data.artifact, value.type, exact.components[0].text)
		case .Bool: constant, default_error = artifact_constant_boolean(data.artifact, value.type, "true" if exact.boolean else "false")
		case .String: constant, default_error = artifact_constant_string(data.artifact, value.type, exact.string_value)
		case .Compound: compound = value.exact
		case: return retained_uncovered_node(input, report)
		}
		if default_error != .None {return default_error}
		default_error = artifact_param_default(data.artifact, symbol, constant, written)
	}
	if default_error != .None {return default_error}
	append(&data.parameter_defaults, Retained_Parameter_Default{
		symbol = symbol, type = value.type, value = constant, compound = compound, is_nil = is_nil, runtime = runtime,
		caller_expression = caller_expression, caller_target = caller_target, caller_whole_call = caller_whole_call,
	})
	return .None
}

@(private="package")
retained_proven_parameter_default :: proc(input: Retained_Check_Input, symbol: Symbol_ID) -> (present, proven: bool, error: Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, false, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return false, false, .Invalid_Symbol}
	value, is_nil, found, default_error := parameter_default_value(data.artifact, symbol)
	if default_error != .None {return false, false, default_error}
	matched := false
	proof := Retained_Parameter_Default{}
	for entry in data.parameter_defaults {
		if entry.symbol != symbol {continue}
		if matched {return true, false, .Invalid_Value}
		proof, matched = entry, true
	}
	if !found && !matched {return false, false, .None}
	if !found || !matched || is_nil != proof.is_nil || value != proof.value {return true, false, .None}
	parameter := artifact.symbols[int(symbol) - 1]
	if parameter.kind != .Variable || parameter.type != proof.type {return true, false, .None}
	if proof.runtime {return true, !proof.caller_expression && !is_nil && value == 0, .None}
	if proof.compound != 0 {
		return true, !is_nil && value == 0 && u64(proof.compound) <= u64(len(data.values)) &&
		             data.values[int(proof.compound) - 1].value.kind == .Compound, .None
	}
	if is_nil {
		nilable, nil_error := retained_nilable(data.artifact, proof.type)
		if nil_error == .Invalid_Kind {return true, false, .None}
		if nil_error != .None {return true, false, nil_error}
		return true, value == 0 && nilable, .None
	}
	if value == 0 || u64(value) > u64(len(artifact.constants)) || artifact.constants[int(value) - 1].type != proof.type {
		return true, false, .None
	}
	return true, true, .None
}

@(private="package", require_results)
retained_caller_expression_default_proof :: proc(input: Retained_Check_Input, parameter: Symbol_ID) -> (Retained_Parameter_Default, bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, false, artifact_error}
	if parameter == 0 || u64(parameter) > u64(len(artifact.symbols)) {return {}, false, .Invalid_Symbol}
	symbol := artifact.symbols[int(parameter) - 1]
	proof := Retained_Parameter_Default{}
	found := false
	for candidate in data.parameter_defaults {
		if candidate.symbol != parameter {continue}
		if found {return {}, false, .Invalid_Value}
		proof, found = candidate, true
	}
	if !found || !proof.caller_expression || !proof.runtime || proof.is_nil ||
	   proof.value != 0 || proof.type != symbol.type || symbol.kind != .Variable ||
	   proof.caller_whole_call == (proof.caller_target != 0) {return {}, false, .None}
	value, is_nil, has_default, default_error := parameter_default_value(data.artifact, parameter)
	if default_error != .None {return {}, false, default_error}
	if !has_default || is_nil || value != 0 {return {}, false, .None}
	return proof, true, .None
}

@(private="package")
retained_capture_caller_expression :: proc(input: Retained_Check_Input, parameter: Symbol_ID, params: Scope_ID, argument: syntax.Node_ID) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	proof, valid, proof_error := retained_caller_expression_default_proof(input, parameter)
	if proof_error != .None || !valid {return false, proof_error}
	if artifact.symbols[int(parameter) - 1].scope != params {return false, .Invalid_Symbol}
	call, call_error := syntax.node(input.tree, input.node)
	if call_error != .None || call.kind != .Call_Expression {return false, .Invalid_Value}
	selected := input.node
	if !proof.caller_whole_call {
		if proof.caller_target == 0 || u64(proof.caller_target) > u64(len(artifact.symbols)) {
			return false, .None
		}
		target := artifact.symbols[int(proof.caller_target) - 1]
		if target.scope != params || target.kind != .Variable {return false, .None}
		target_name := member_name(artifact, target)
		target_index, index := -1, 0
		for member, member_index in artifact.symbols {
			if member.scope != params {continue}
			if Symbol_ID(member_index + 1) == proof.caller_target {target_index = index}
			index += 1
		}
		if target_index < 0 || target_name == "" || target_name == "_" {return false, .None}
		selected = 0
		positional := 0
		for current := argument; current != 0; {
			node, node_error := syntax.node(input.tree, current)
			if node_error != .None {return false, .Invalid_Value}
			if node.kind == .Named_Argument {
				name, named_value, name_error := retained_named_call_argument(input, current)
				if name_error == .Uncovered_Construct {return false, .None}
				if name_error != .None {return false, name_error}
				if name == target_name {selected = named_value}
			} else {
				if node.kind == .Spread_Argument {return false, .None}
				if positional == target_index {selected = current}
				positional += 1
			}
			next, next_error := syntax.next_sibling(input.tree, current)
			if next_error != .None {return false, .Invalid_Value}
			current = next
		}
	}
	text := ""
	buffer: []u8
	defer if buffer != nil {delete(buffer, input.scratch)}
	if selected != 0 {
		capacity := 64
		for {
			buffer = make([]u8, capacity, input.scratch)
			if buffer == nil {return false, .Allocation_Failed}
			rendered, render_error := retained_expression_diagnostic_text(input, selected, buffer)
			if render_error == .Too_Small {
				delete(buffer, input.scratch)
				buffer = nil
				if capacity > max(int) / 2 {return false, .Too_Large}
				capacity *= 2
				continue
			}
			if render_error == .Invalid_Kind {return false, .None}
			if render_error != .None {return false, render_error}
			text = rendered
			break
		}
	}
	if len(data.caller_expressions) == max(int) {return false, .Too_Large}
	if data.caller_expressions == nil {
		entries, allocation_error := make([dynamic]Retained_Caller_Expression_Value, 0, 0, data.allocator)
		if allocation_error != nil {return false, .Allocation_Failed}
		data.caller_expressions = entries
	}
	if reserve(&data.caller_expressions, len(data.caller_expressions) + 1) != nil {return false, .Allocation_Failed}
	exact, exact_error := retained_store_exact(data, 0, exact_string(text))
	if exact_error != .None {return false, exact_error}
	append(&data.caller_expressions, Retained_Caller_Expression_Value{{input.node, call.span}, parameter, exact})
	return true, .None
}
