package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_generic_record_instance :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, first: syntax.Node_ID) -> (Retained_Generic_Instance, Error) {
	type, error := retained_builtin_type_argument(input, id, report, first)
	if error != .None {return {}, error}
	data := (^Retained_Checker_Data)(input.checker)
	identity, identity_error := type_identity(data.artifact, type)
	if identity_error != .None {return {}, identity_error}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	for record in artifact.generic_instances {
		if record.kind != .Record || record.type != identity {continue}
		if record.state != .Complete || u64(record.first) + u64(record.count) > u64(len(artifact.generic_arguments)) {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		path: [65]Type_ID
		if !retained_type_proven(artifact, type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
		return record, .None
	}
	return {}, retained_uncovered_builtin(input, id, report)
}

@(private="package")
retained_builtin_generic_record_count :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	record, error := retained_builtin_generic_record_instance(input, id, report, first)
	if error != .None {return {}, error}
	return retained_builtin_integer(input, node, u64(record.count))
}

@(private="package")
retained_builtin_generic_record_value :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	record, error := retained_builtin_generic_record_instance(input, id, report, first)
	if error != .None {return {}, error}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = second, 0
	index, index_error := check_retained_expression(nested, report)
	if index_error != .None {return {}, index_error}
	data := (^Retained_Checker_Data)(input.checker)
	#partial switch index.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	if index.type == 0 {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	class, class_error := retained_value_class(data.artifact, index.type)
	if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
	if class_error != .None {return {}, class_error}
	if index.mode != .Constant || class != .Integer {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		index_node, node_error := syntax.node(input.tree, second)
		if node_error != .None {return {}, .Invalid_Value}
		finding := diagnostic.Message{
			code = "SEM013", severity = .Error, primary = index_node.span,
			message = "Expected a constant integer for the index of record parameter value",
		}
		if finding_error := retained_record_diagnostic(input.diagnostics, finding); finding_error != .None {return {}, finding_error}
		return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
	}
	if index.exact == 0 || u64(index.exact) > u64(len(data.values)) || !target.valid_description(input.description) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	value := data.values[int(index.exact) - 1].value
	destination, destination_error := retained_exact_destination(input.description, .Int)
	if destination_error != .None {return {}, destination_error}
	converted_digits: [32]u8
	converted, convert_error := exact_convert(value, destination, converted_digits[:], input.scratch)
	if convert_error == .Invalid_Kind || convert_error == .Invalid_Value || convert_error == .Overflow || convert_error == .Truncates {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	if convert_error != .None {return {}, convert_error}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	digits: [32]u8
	for offset in 0 ..< record.count {
		text := render_u64(u64(offset), digits[:])
		candidate := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
		match, compare_error := exact_compare(.Equal, value, candidate, input.scratch)
		if compare_error != .None {return {}, compare_error}
		if !match {continue}
		argument := artifact.generic_arguments[int(record.first + offset)]
		result := Retained_Operand{mode = argument.mode, type = argument.type, provenance = {input.node, node.span}}
		if argument.mode == .Type {return result, .None}
		if argument.mode != .Constant {return {}, retained_uncovered_builtin(input, id, report)}
		exact, exact_error := retained_generic_exact(artifact, argument)
		if exact_error != .None {return {}, exact_error}
		result.exact, error = retained_store_exact(data, 0, exact)
		return result, error
	}
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	index_node, node_error := syntax.node(input.tree, second)
	if node_error != .None {return {}, .Invalid_Value}
	number := converted.components[0].text
	message: [192]u8
	at: int
	if len(number) > 0 && number[0] == '-' {
		at = copy(message[:], "Expected a non-negative integer for the index of record parameter value, got ")
	} else {
		at = copy(message[:], "Index of record parameter value out of bounds, expected 0..<")
		at += copy(message[at:], render_u64(u64(record.count), digits[:]))
		at += copy(message[at:], ", got ")
	}
	at += copy(message[at:], number)
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = index_node.span, message = string(message[:at])}
	if finding_error := retained_record_diagnostic(input.diagnostics, finding); finding_error != .None {return {}, finding_error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}
