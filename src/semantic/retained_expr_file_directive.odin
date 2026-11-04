package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_file_string_argument :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, argument: syntax.Node_ID, name: string, type_for_message: Type_ID = 0) -> (Retained_Operand, bool, Error) {
	nested := input
	nested.node, nested.expected_type = argument, 0
	operand, error := check_retained_expression(nested, report)
	if error != .None {return {}, false, error}
	if (operand.mode != .Constant && operand.mode != .Variable && operand.mode != .Value) || operand.type == 0 {
		return {}, false, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error != .None && class_error != .Invalid_Kind {return {}, false, class_error}
	is_string := class_error == .None && class == .String
	if operand.mode == .Constant && is_string {
		if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, false, .Invalid_Value}
		if data.values[int(operand.exact)-1].value.kind != .String {
			return {}, false, retained_uncovered_node(input, report)
		}
		return operand, true, .None
	}
	if input.diagnostics == nil {return {}, false, retained_uncovered_node(input, report)}
	argument_node, node_error := syntax.node(input.tree, argument)
	if node_error != .None {return {}, false, .Invalid_Value}
	buffer: [192]u8
	at := copy(buffer[:], "'#")
	at += copy(buffer[at:], name)
	if name == "exists" || operand.mode != .Constant {
		at += copy(buffer[at:], "' expected a constant string argument")
	} else {
		message_type := operand.type if type_for_message == 0 else type_for_message
		basic, basic_error := retained_basic_info(data.artifact, message_type)
		if basic_error == .Invalid_Kind {return {}, false, retained_uncovered_node(input, report)}
		if basic_error != .None {return {}, false, basic_error}
		spelling := retained_basic_spelling(basic)
		if spelling == "" {return {}, false, retained_uncovered_node(input, report)}
		at += copy(buffer[at:], "' expected a constant string, got ")
		at += copy(buffer[at:], spelling)
	}
	finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = argument_node.span, message = string(buffer[:at])}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {
		return {}, false, record_error
	}
	return {}, false, .None
}

@(private="package")
retained_file_directive :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, arguments: syntax.Node_ID, name: string) -> (Retained_Operand, Error) {
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None || first == 0 {return {}, .Invalid_Value}
	operand, valid, error := retained_file_string_argument(input, report, first, name)
	if error != .None {return {}, error}
	if !valid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if name == "exists" {
		if input.file_reader.read == nil {return retained_expr_uncovered(input, report)}
		data := (^Retained_Checker_Data)(input.checker)
		path := data.values[int(operand.exact)-1].value.string_value
		result, read_error := input.file_reader.read(input.file_reader.user_data, node.span.file, path, .Exists, nil, nil)
		if read_error != .None {return {}, read_error}
		if result.content_count != 0 || result.path_count != 0 {return {}, .Invalid_Value}
		if result.status != .Found && result.status != .Not_Found && result.status != .Permission {
			return retained_expr_uncovered(input, report)
		}
		type, type_error := retained_untyped_basic(data.artifact, .Bool)
		if type_error != .None {return {}, type_error}
		exact, exact_error := retained_store_exact(data, 0, exact_bool(result.status == .Found))
		if exact_error != .None {return {}, exact_error}
		return {mode = .Constant, type = type, exact = exact, provenance = {input.node, node.span}}, .None
	}
	if name == "load" {
		return retained_file_load(input, report, node, arguments, operand)
	}
	if name == "load_hash" || name == "hash" {
		second, second_error := syntax.next_sibling(input.tree, first)
		if second_error != .None || second == 0 {return {}, .Invalid_Value}
		algorithm, second_valid, check_error := retained_file_string_argument(input, report, second, name, operand.type)
		if check_error != .None {return {}, check_error}
		if !second_valid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
		data := (^Retained_Checker_Data)(input.checker)
		value_id := operand.exact
		if name == "load_hash" {
			path := data.values[int(operand.exact)-1].value.string_value
			loaded, found, read_error := retained_file_read_contents(input, report, node, path, name)
			if read_error != .None {return {}, read_error}
			if !found {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
			value_id = loaded
		}
		bytes := data.values[int(value_id)-1].value.string_value
		kind := data.values[int(algorithm.exact)-1].value.string_value
		value, known := retained_hash_bytes(bytes, kind)
		if !known {return retained_expr_uncovered(input, report)}
		return retained_builtin_integer(input, node, value)
	}
	return retained_expr_uncovered(input, report)
}
