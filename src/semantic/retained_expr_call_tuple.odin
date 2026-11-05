package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
retained_named_binding_error :: proc(input: Retained_Check_Input, name: string, span: source.Span, duplicate: bool) -> Error {
	if len(name) > max(int) - 128 {return .Too_Large}
	text := make([]u8, len(name) + 128, input.scratch)
	if text == nil {return .Allocation_Failed}
	defer delete(text, input.scratch)
	messages: [1]diagnostic.Message
	state := name_check_state{messages = messages[:], text = text}
	if duplicate {
		emit_duplicate_param(&state, span, name)
	} else {
		emit_unknown_param(&state, span, name)
	}
	count, error := drained(&state)
	if error != .None {return error}
	if count != 1 {return .Invalid_Value}
	return retained_record_diagnostic(input.diagnostics, messages[0])
}

@(private="package")
retained_partial_call :: proc(
	input: Retained_Check_Input, report: ^Uncovered_Report, procedure: Type_ID,
	params, results: Scope_ID, argument: syntax.Node_ID, parameter_count: int, node: syntax.Node,
	receiver: ^Retained_Operand = nil,
) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	Parameter :: struct {symbol: Symbol_ID, type: Type_ID, bound: bool}
	parameters: []Parameter
	if parameter_count > 0 {
		parameters = make([]Parameter, parameter_count, input.scratch)
		if parameters == nil {return {}, .Allocation_Failed}
	}
	defer if parameters != nil {delete(parameters, input.scratch)}
	Binding_Error :: struct {name: string, span: source.Span, duplicate: bool}
	binding_errors := make([dynamic]Binding_Error, 0, 0, input.scratch)
	defer delete(binding_errors)
	at := 0
	for symbol, index in artifact.symbols {
		if symbol.scope != params {continue}
		if at >= len(parameters) || symbol.type == 0 {return {}, .Invalid_Value}
		parameters[at] = {Symbol_ID(index + 1), symbol.type, false}
		at += 1
	}
	if at != parameter_count {return {}, .Invalid_Value}
	at = 0
	if receiver != nil {
		if len(parameters) == 0 {return retained_expr_uncovered(input, report)}
		value, conversion_error := retained_convert_call_argument(input, receiver^, parameters[0].type)
		if conversion_error == .Invalid_Kind || conversion_error == .Invalid_Value || conversion_error == .Overflow || conversion_error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if conversion_error != .None {return {}, conversion_error}
		any_int := artifact.symbols[int(parameters[0].symbol) - 1].any_int
		matches, match_error := retained_fixed_call_argument_matches(input, value, parameters[0].type, any_int)
		if match_error != .None {return {}, match_error}
		if !matches {return retained_expr_uncovered(input, report)}
		parameters[0].bound = true
		at = 1
	}
	for current := argument; current != 0; {
		arg_node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		named := arg_node.kind == .Named_Argument
		slot := at
		value_id := current
		name := ""
		if named {
			named_name, named_value, name_error := retained_named_call_argument(input, current)
			if name_error == .Uncovered_Construct {return retained_expr_uncovered(input, report)}
			if name_error != .None {return {}, name_error}
			name = named_name
			if len(name) == 0 {return retained_expr_uncovered(input, report)}
			slot = -1
			if name != "_" {
				for parameter, index in parameters {
					if member_name(artifact, artifact.symbols[int(parameter.symbol) - 1]) == name {
						slot = index
						break
					}
				}
			}
			value_id = named_value
		} else if !retained_is_expression(arg_node.kind) || at >= len(parameters) {
			return retained_expr_uncovered(input, report)
		}
		binding_error := named && (slot < 0 || parameters[slot].bound)
		nested := input
		nested.node, nested.expected_type = value_id, 0
		if slot >= 0 {nested.expected_type = parameters[slot].type}
		before := 0
		if input.diagnostics != nil {before = input.diagnostics.message_count}
		value, value_error := check_retained_expression(nested, report)
		if value_error != .None {return {}, value_error}
		if (input.diagnostics != nil && input.diagnostics.message_count != before) ||
		   (value.mode != .Value && value.mode != .Variable && value.mode != .Constant) || value.type == 0 {
			return retained_expr_uncovered(input, report)
		}
		is_tuple, tuple_error := retained_operand_is_tuple(data.artifact, value)
		if tuple_error != .None {return {}, tuple_error}
		if binding_error {
			if is_tuple {return retained_expr_uncovered(input, report)}
			if append(&binding_errors, Binding_Error{name, arg_node.span, slot >= 0}) != 1 {
				return {}, .Allocation_Failed
			}
			next, next_error := syntax.next_sibling(input.tree, current)
			if next_error != .None {return {}, .Invalid_Value}
			current = next
			continue
		}
		if is_tuple {
			if named || value.mode != .Value {return retained_expr_uncovered(input, report)}
			tuple_size, size_error := tuple_count(data.artifact, value.type)
			if size_error != .None {return {}, size_error}
			if tuple_size < 1 || tuple_size > len(parameters) - at {return retained_expr_uncovered(input, report)}
			for i in 0..<tuple_size {
				element, element_error := tuple_element(data.artifact, value.type, i)
				if element_error != .None {return {}, element_error}
				any_int := artifact.symbols[int(parameters[at].symbol) - 1].any_int
				equal, equal_error := retained_fixed_call_argument_matches(input, {mode = .Value, type = element}, parameters[at].type, any_int)
				if equal_error != .None {return {}, equal_error}
				if !equal || parameters[at].bound {return retained_expr_uncovered(input, report)}
				parameters[at].bound = true
				at += 1
			}
		} else {
			value, value_error = retained_convert_call_argument(input, value, parameters[slot].type)
			if value_error == .Invalid_Kind || value_error == .Invalid_Value || value_error == .Overflow || value_error == .Truncates {
				return retained_expr_uncovered(input, report)
			}
			if value_error != .None {return {}, value_error}
			any_int := artifact.symbols[int(parameters[slot].symbol) - 1].any_int
			equal, equal_error := retained_fixed_call_argument_matches(input, value, parameters[slot].type, any_int)
			if equal_error != .None {return {}, equal_error}
			if !equal {return retained_expr_uncovered(input, report)}
			parameters[slot].bound = true
			if !named {at += 1}
		}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return {}, .Invalid_Value}
		current = next
	}
	missing: Symbol_ID
	missing_count := 0
	for parameter in parameters {
		if !parameter.bound {
			has_default, proven, default_error := retained_proven_parameter_default(input, parameter.symbol)
			if default_error != .None {return {}, default_error}
			if has_default {
				if !proven {
					if receiver != nil {return retained_expr_uncovered(input, report)}
					captured, capture_error := retained_capture_caller_expression(input, parameter.symbol, params, argument)
					if capture_error != .None {return {}, capture_error}
					if !captured {return retained_expr_uncovered(input, report)}
				}
				continue
			}
			if missing == 0 {missing = parameter.symbol}
			missing_count += 1
		}
	}
	if receiver != nil && (missing_count > 0 || len(binding_errors) > 0) {
		return retained_expr_uncovered(input, report)
	}
	if missing_count > 0 || len(binding_errors) > 0 {
		if input.diagnostics == nil || (len(binding_errors) > 0 && missing_count > 1) {
			return retained_expr_uncovered(input, report)
		}
		supported, signature_error := retained_call_signature_supported(input, params, results, allow_any_int = true, allow_defaults = true)
		if signature_error != .None {return {}, signature_error}
		if !supported {return retained_expr_uncovered(input, report)}
		sink := input.diagnostics
		message_count, label_count := sink.message_count, sink.label_count
		note_count, text_count := sink.note_count, sink.text_count
		committed := false
		defer if !committed {
			sink.message_count, sink.label_count = message_count, label_count
			sink.note_count, sink.text_count = note_count, text_count
		}
		if missing != 0 {
			_, missing_error := retained_call_missing(input, report, params, results, missing, node, allow_any_int = true, allow_defaults = true)
			if missing_error != .None {return {}, missing_error}
		}
		for binding in binding_errors {
			if binding_error := retained_named_binding_error(input, binding.name, binding.span, binding.duplicate); binding_error != .None {
				return {}, binding_error
			}
		}
		result_type: Type_ID
		if missing == 0 {
			result_type, signature_error = procedure_result_type(data.artifact, procedure)
			if signature_error != .None {return {}, signature_error}
		}
		committed = true
		if missing != 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
		if result_type == 0 {return {mode = .No_Value, provenance = {input.node, node.span}}, .None}
		return {mode = .Value, type = result_type, provenance = {input.node, node.span}}, .None
	}
	result, result_error := procedure_result_type(data.artifact, procedure)
	if result_error != .None {return {}, result_error}
	if result == 0 {return {mode = .No_Value, provenance = {input.node, node.span}}, .None}
	return {mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
