package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_generic_record_instance :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, first: syntax.Node_ID) -> (Retained_Generic_Instance, bool, Error) {
	operand, error := retained_builtin_expression_or_type(input, report, first)
	if error != .None {return {}, false, error}
	data := (^Retained_Checker_Data)(input.checker)
	if operand.mode == .Generic_Record && id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value) {
		if operand.generic_record_owner == 0 || input.diagnostics == nil {return {}, false, retained_uncovered_builtin(input, id, report)}
		kind, kind_error := symbol_kind(data.artifact, operand.generic_record_owner)
		if kind_error != .None {return {}, false, kind_error}
		if kind != .Constant {return {}, false, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, first)
		if argument_error != .None {return {}, false, .Invalid_Value}
		if finding_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM013", severity = .Error, primary = argument.span,
			message = "Expected a specialized polymorphic record type for 'type_polymorphic_record_parameter_value'",
		}); finding_error != .None {return {}, false, finding_error}
		return {}, false, .None
	}
	if operand.mode != .Type {
		#partial switch operand.mode {
		case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
		     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
		case: return {}, false, retained_uncovered_builtin(input, id, report)
		}
		if operand.type == 0 || input.diagnostics == nil {return {}, false, retained_uncovered_builtin(input, id, report)}
		info, info_error := type_info(data.artifact, operand.type)
		if info_error != .None {return {}, false, info_error}
		if info.kind == .Tuple || info.kind == .Poly {return {}, false, retained_uncovered_builtin(input, id, report)}
		argument, argument_error := syntax.node(input.tree, first)
		if argument_error != .None {return {}, false, .Invalid_Value}
		message := "Expected a record type for 'type_polymorphic_record_parameter_count'"
		if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value) {
			message = "Expected a record type for 'type_polymorphic_record_parameter_value'"
		}
		if finding_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM013", severity = .Error, primary = argument.span, message = message,
		}); finding_error != .None {return {}, false, finding_error}
		return {}, false, .None
	}
	type := operand.type
	if type == 0 {return {}, false, retained_uncovered_builtin(input, id, report)}
	identity, identity_error := type_identity(data.artifact, type)
	if identity_error != .None {return {}, false, identity_error}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, false, artifact_error}
	current := identity
	for _ in 0..=len(artifact.types) {
		for record in artifact.generic_instances {
			if record.kind != .Record || record.type != current {continue}
			if record.state != .Complete || u64(record.first) + u64(record.count) > u64(len(artifact.generic_arguments)) {
				return {}, false, retained_uncovered_builtin(input, id, report)
			}
			path: [65]Type_ID
			if !retained_type_proven(artifact, type, &path, 0) {return {}, false, retained_uncovered_builtin(input, id, report)}
			return record, true, .None
		}
		info, info_error := type_info(data.artifact, current)
		if info_error != .None {return {}, false, info_error}
		if info.kind != .Distinct {break}
		if info.elem_a == 0 {return {}, false, retained_uncovered_builtin(input, id, report)}
		next, next_error := type_identity(data.artifact, info.elem_a)
		if next_error != .None {return {}, false, next_error}
		current = next
	}
	path: [65]Type_ID
	if !retained_type_proven(artifact, type, &path, 0) {return {}, false, retained_uncovered_builtin(input, id, report)}
	base, base_error := retained_underlying_type(data.artifact, type)
	if base_error != .None {return {}, false, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, false, info_error}
	if info.kind == .Struct || info.kind == .Union || input.diagnostics == nil {
		return {}, false, retained_uncovered_builtin(input, id, report)
	}
	argument, argument_error := syntax.node(input.tree, first)
	if argument_error != .None {return {}, false, .Invalid_Value}
	message := "Expected a record type for 'type_polymorphic_record_parameter_count'"
	if id == Builtin_ID(Builtin_Kind.Intrinsic_Type_Polymorphic_Record_Parameter_Value) {
		message = "Expected a specialized polymorphic record type for 'type_polymorphic_record_parameter_value'"
	}
	if finding_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM013", severity = .Error, primary = argument.span, message = message,
	}); finding_error != .None {return {}, false, finding_error}
	return {}, false, .None
}

@(private="package")
retained_builtin_generic_record_count :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	record, valid, error := retained_builtin_generic_record_instance(input, id, report, first)
	if error != .None {return {}, error}
	if !valid {return retained_builtin_integer(input, node, 0)}
	return retained_builtin_integer(input, node, u64(record.count))
}

@(private="package")
retained_builtin_generic_record_value :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	record, valid, error := retained_builtin_generic_record_instance(input, id, report, first)
	if error != .None {return {}, error}
	if !valid {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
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
	integer := class_error == .None && class == .Integer
	if class_error == .Invalid_Kind {
		base, base_error := retained_underlying_type(data.artifact, index.type)
		if base_error != .None {return {}, base_error}
		info, info_error := type_info(data.artifact, base)
		if info_error != .None {return {}, info_error}
		if info.kind != .Enum && info.kind != .Bit_Set {return {}, retained_uncovered_builtin(input, id, report)}
		type_data, type_data_error := artifact_data(data.artifact)
		if type_data_error != .None {return {}, type_data_error}
		path: [65]Type_ID
		if !retained_type_proven(type_data, index.type, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
	} else if class_error != .None {
		return {}, class_error
	}
	if index.mode != .Constant || !integer {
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
