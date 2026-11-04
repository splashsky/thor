package semantic

import "../syntax"
import "../source"
import "../diagnostic"

@(private="package")
retained_variadic_named_conflict :: proc(input: Retained_Check_Input, name: string, span: source.Span) -> Error {
	prefix := "Variadic parameters already handled with a named argument '"
	suffix := "' in procedure call"
	if len(name) > max(int) - len(prefix) - len(suffix) {return .Too_Large}
	message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], name)
	at += copy(message[at:], suffix)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = span, message = string(message[:at]),
	})
}

@(private="package")
retained_variadic_call :: proc(
	input: Retained_Check_Input, report: ^Uncovered_Report, procedure: Type_ID,
	params, results: Scope_ID, argument: syntax.Node_ID, parameter_count, variadic: int, node: syntax.Node, c_vararg: bool,
	callee: Symbol_ID,
) -> (Retained_Operand, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if parameter_count < 1 || variadic < 0 || variadic >= parameter_count {return retained_expr_uncovered(input, report)}
	Parameter :: struct {symbol: Symbol_ID, type: Type_ID, bound: bool}
	parameters := make([]Parameter, parameter_count, input.scratch)
	if parameters == nil {return {}, .Allocation_Failed}
	defer delete(parameters, input.scratch)
	Binding_Error :: struct {name: string, span: source.Span, duplicate: bool}
	binding_errors := make([dynamic]Binding_Error, 0, 0, input.scratch)
	defer delete(binding_errors)
	at := 0
	for symbol, index in artifact.symbols {
		if symbol.scope != params {continue}
		if at >= len(parameters) {return {}, .Invalid_Value}
		parameters[at] = {Symbol_ID(index + 1), symbol.type, false}
		at += 1
	}
	if at != parameter_count {return {}, .Invalid_Value}
	slice, slice_error := type_info(checker.artifact, parameters[variadic].type)
	if slice_error != .None {return {}, slice_error}
	if slice.kind != .Slice || slice.elem_a == 0 {return retained_expr_uncovered(input, report)}
	at = 0
	variadic_used := false
	variadic_conflict := false
	spread_span: source.Span
	for current := argument; current != 0; {
		arg_node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None {return {}, .Invalid_Value}
		named := arg_node.kind == .Named_Argument
		spread := arg_node.kind == .Spread_Argument
		if c_vararg && named {return retained_expr_uncovered(input, report)}
		value_id, slot := current, at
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
			if slot == variadic && variadic_used {variadic_conflict = true}
			value_id = named_value
		} else if spread {
			if at != variadic || variadic_used {return retained_expr_uncovered(input, report)}
			if next != 0 {
				next_node, next_node_error := syntax.node(input.tree, next)
				if next_node_error != .None {return {}, .Invalid_Value}
				if next_node.kind != .Named_Argument {return retained_expr_uncovered(input, report)}
			}
			value, spread_error := retained_spread_call_argument(input, current)
			if spread_error != .None {return {}, spread_error}
			value_id = value
			if c_vararg {
				marker, marker_error := syntax.first_child(input.tree, current)
				if marker_error != .None || marker == 0 {return {}, .Invalid_Value}
				marker_node, marker_node_error := syntax.node(input.tree, marker)
				if marker_node_error != .None {return {}, .Invalid_Value}
				spread_span = marker_node.span
				spread_span.end = spread_span.start
			}
		} else if !retained_is_expression(arg_node.kind) {
			return retained_expr_uncovered(input, report)
		}
		binding_error := named && (slot < 0 || parameters[slot].bound)
		expected: Type_ID
		if slot >= 0 {expected = parameters[slot].type}
		if !named && !spread && slot == variadic {expected = slice.elem_a}
		nested := input
		nested.node, nested.expected_type = value_id, expected
		before := 0
		if input.diagnostics != nil {before = input.diagnostics.message_count}
		value, value_error := check_retained_expression(nested, report)
		if value_error != .None {return {}, value_error}
		if (input.diagnostics != nil && input.diagnostics.message_count != before) ||
		   (value.mode != .Value && value.mode != .Variable && value.mode != .Constant) || value.type == 0 {
			return retained_expr_uncovered(input, report)
		}
		is_tuple, tuple_error := retained_operand_is_tuple(checker.artifact, value)
		if tuple_error != .None {return {}, tuple_error}
		if binding_error {
			if is_tuple {return retained_expr_uncovered(input, report)}
			if append(&binding_errors, Binding_Error{name, arg_node.span, slot >= 0}) != 1 {
				return {}, .Allocation_Failed
			}
			current = next
			continue
		}
		if is_tuple {
			if named || spread || value.mode != .Value {return retained_expr_uncovered(input, report)}
			count, count_error := tuple_count(checker.artifact, value.type)
			if count_error != .None {return {}, count_error}
			if count < 1 {return retained_expr_uncovered(input, report)}
			for i in 0..<count {
				expected = parameters[at].type
				if at == variadic {expected = slice.elem_a}
				element, element_error := tuple_element(checker.artifact, value.type, i)
				if element_error != .None {return {}, element_error}
				any_int := at != variadic && artifact.symbols[int(parameters[at].symbol) - 1].any_int
				equal, equal_error := retained_call_argument_matches(input, {mode = .Value, type = element}, expected, any_int)
				if equal_error != .None {return {}, equal_error}
				if !equal || parameters[at].bound {return retained_expr_uncovered(input, report)}
				if at == variadic {
					variadic_used = true
				} else {
					parameters[at].bound = true
					at += 1
				}
			}
		} else {
			basic, basic_error := retained_basic_info(checker.artifact, value.type)
			if basic_error != .None && basic_error != .Invalid_Kind {return {}, basic_error}
			if basic_error == .None && basic.untyped != .Invalid {
				value, value_error = retained_convert_to_typed(input, value, expected)
				if value_error == .Invalid_Kind || value_error == .Invalid_Value || value_error == .Overflow || value_error == .Truncates {
					return retained_expr_uncovered(input, report)
				}
				if value_error != .None {return {}, value_error}
			}
			any_int := slot != variadic && artifact.symbols[int(parameters[slot].symbol) - 1].any_int
			equal, equal_error := retained_call_argument_matches(input, value, expected, any_int)
			if equal_error != .None {return {}, equal_error}
			if !equal {return retained_expr_uncovered(input, report)}
			if spread {
				variadic_used = true
			} else if named {
				parameters[slot].bound = true
			} else if slot == variadic {
				variadic_used = true
			} else {
				parameters[slot].bound = true
				at += 1
			}
		}
		current = next
	}
	missing: Symbol_ID
	missing_count := 0
	for parameter, index in parameters {
		if index == variadic {continue}
		if !parameter.bound {
			has_default, proven, default_error := retained_proven_parameter_default(input, parameter.symbol)
			if default_error != .None {return {}, default_error}
			if has_default {
				if !proven || c_vararg {return retained_expr_uncovered(input, report)}
				continue
			}
			if missing == 0 {missing = parameter.symbol}
			missing_count += 1
		}
	}
	if spread_span.file != 0 {
		if missing_count != 0 || len(binding_errors) != 0 || variadic_conflict ||
		   input.diagnostics == nil || callee == 0 {return retained_expr_uncovered(input, report)}
		name, name_error := symbol_name(checker.artifact, callee)
		if name_error != .None {return {}, name_error}
		if len(name) == 0 {return retained_expr_uncovered(input, report)}
		prefix := "Cannot use '..' in call to a '#c_vararg' variadic procedure: '"
		suffix := "'"
		if len(name) > max(int) - len(prefix) - len(suffix) {return {}, .Too_Large}
		message := make([]u8, len(prefix) + len(name) + len(suffix), input.scratch)
		if message == nil {return {}, .Allocation_Failed}
		defer delete(message, input.scratch)
		write_at := copy(message, prefix)
		write_at += copy(message[write_at:], name)
		write_at += copy(message[write_at:], suffix)
		if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = spread_span, message = string(message[:write_at]),
		}); diagnostic_error != .None {return {}, diagnostic_error}
		return {mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if missing_count > 0 || len(binding_errors) > 0 || variadic_conflict {
		if input.diagnostics == nil || len(binding_errors) > 0 && missing_count > 1 ||
		   variadic_conflict && missing_count > 0 {
			return retained_expr_uncovered(input, report)
		}
		sink := input.diagnostics
		message_count, label_count := sink.message_count, sink.label_count
		note_count, text_count := sink.note_count, sink.text_count
		committed := false
		defer if !committed {
			sink.message_count, sink.label_count = message_count, label_count
			sink.note_count, sink.text_count = note_count, text_count
		}
		if variadic_conflict {
			name := member_name(artifact, artifact.symbols[int(parameters[variadic].symbol) - 1])
			if conflict_error := retained_variadic_named_conflict(input, name, node.span); conflict_error != .None {
				return {}, conflict_error
			}
		}
		if missing != 0 {
			_, missing_error := retained_call_missing(input, report, params, results, missing, node, true, !c_vararg)
			if missing_error != .None {return {}, missing_error}
		}
		for binding in binding_errors {
			if binding_error := retained_named_binding_error(input, binding.name, binding.span, binding.duplicate); binding_error != .None {
				return {}, binding_error
			}
		}
		if missing != 0 || variadic_conflict {
			committed = true
			return {mode = .Invalid, provenance = {input.node, node.span}}, .None
		}
		result, result_error := procedure_result_type(checker.artifact, procedure)
		if result_error != .None {return {}, result_error}
		committed = true
		if result == 0 {return {mode = .No_Value, provenance = {input.node, node.span}}, .None}
		return {mode = .Value, type = result, provenance = {input.node, node.span}}, .None
	}
	result, result_error := procedure_result_type(checker.artifact, procedure)
	if result_error != .None {return {}, result_error}
	if result == 0 {return {mode = .No_Value, provenance = {input.node, node.span}}, .None}
	return {mode = .Value, type = result, provenance = {input.node, node.span}}, .None
}
