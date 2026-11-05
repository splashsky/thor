package semantic

import "../syntax"

@(private="package")
Retained_Generic_Header_Argument :: struct {
	node: syntax.Node_ID,
	parameter: int,
	symbolic: bool,
	operand: Retained_Operand,
}

@(private="package", require_results)
retained_generic_header_record :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header, depth: int) -> (bool, Error) {
	callee, callee_error := syntax.first_child(input.tree, id)
	if callee_error != .None || callee == 0 {return false, .Invalid_Value}
	args, args_error := syntax.next_sibling(input.tree, callee)
	if args_error != .None || args == 0 {return false, .Invalid_Value}
	args_node, args_node_error := syntax.node(input.tree, args)
	after, after_error := syntax.next_sibling(input.tree, args)
	if args_node_error != .None || args_node.kind != .Argument_List || after_error != .None || after != 0 {
		return false, .Invalid_Value
	}
	independent, independent_error := retained_generic_default_independent(input, callee, header)
	if independent_error != .None || !independent {return independent, independent_error}
	nested := input
	nested.node, nested.expected_type, nested.diagnostics = callee, 0, nil
	local_report: Uncovered_Report
	callee_operand, operand_error := check_retained_expression(nested, &local_report)
	if operand_error == .Uncovered_Construct || operand_error == .Unresolved {return false, .None}
	if operand_error != .None {return false, operand_error}
	if callee_operand.mode != .Generic_Record || callee_operand.generic_record_owner == 0 {return false, .None}
	record, recognized, record_error := retained_generic_record_declaration(nested, callee_operand.generic_record_owner, &local_report)
	if record_error == .Uncovered_Construct || record_error == .Unresolved {return false, .None}
	if record_error != .None {return false, record_error}
	if !recognized {return false, .None}
	defer delete(record.parameters)
	arguments, allocation_error := make([dynamic]Retained_Generic_Header_Argument, 0, len(record.parameters), input.scratch)
	if allocation_error != nil {delete(arguments); return false, .Allocation_Failed}
	defer delete(arguments)
	seen := make([]bool, len(record.parameters), input.scratch)
	if len(record.parameters) != 0 && seen == nil {return false, .Allocation_Failed}
	defer delete(seen, input.scratch)
	named := false
	for argument, argument_error := syntax.first_child(input.tree, args); argument != 0; {
		if argument_error != .None {return false, .Invalid_Value}
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return false, .Invalid_Value}
		value := argument
		parameter := len(arguments)
		if node.kind == .Named_Argument {
			named = true
			name, named_value, name_error := retained_named_call_argument(input, argument)
			if name_error == .Uncovered_Construct {return false, .None}
			if name_error != .None {return false, name_error}
			value, parameter = named_value, -1
			for candidate, i in record.parameters {
				if candidate.name == name {parameter = i; break}
			}
			if parameter < 0 {return false, .None}
		} else if named {
			return false, .None
		}
		if parameter < len(seen) {
			if seen[parameter] {return false, .None}
			seen[parameter] = true
		}
		inner, inner_node, shape_error := retained_builtin_unparen(input.tree, value)
		if shape_error != .None {return false, shape_error}
		symbolic, symbolic_error := retained_generic_type_polymorphic(input, value, header)
		if symbolic_error != .None {return false, symbolic_error}
		if !symbolic {
			argument_independent, argument_independent_error := retained_generic_default_independent(input, value, header)
			if argument_independent_error != .None {return false, argument_independent_error}
			symbolic = !argument_independent
		}
		checked := Retained_Generic_Header_Argument{node = value, parameter = parameter}
		if symbolic {
			if parameter < len(record.parameters) && record.parameters[parameter].type != 0 &&
			   inner_node.kind == .Polymorphic_Type {
				_, _, name_error := retained_generic_syntax_name(input, inner)
				if name_error == .Uncovered_Construct {return false, .None}
				if name_error != .None {return false, name_error}
				marker, marker_error := syntax.first_child(input.tree, inner)
				name, name_node_error := syntax.next_sibling(input.tree, marker)
				if marker_error != .None || name_node_error != .None || name == 0 {return false, .Invalid_Value}
				header.polymorphic = true
				if add_error := retained_generic_header_name(input, name, false, header, true, true); add_error != .None {
					return false, add_error
				}
			} else if inner_node.kind == .Identifier_Expression {
				name, name_error := retained_generic_syntax_identifier(input, inner)
				if name_error != .None {return false, name_error}
				found := false
				for previous in header.names {
					if previous.name == name && (previous.type_parameter || previous.symbolic_count || previous.polymorphic_type) {
						found = true
						break
					}
				}
				if !found {return false, .None}
			} else {
				known, known_error := retained_generic_declaration_type(input, value, header, depth + 1)
				if known_error == .Uncovered_Construct || known_error == .Unresolved {return false, .None}
				if known_error != .None || !known {return known, known_error}
			}
			checked.symbolic = true
		} else {
			argument_input := input
			argument_input.node, argument_input.expected_type, argument_input.diagnostics = value, 0, nil
			operand, check_error := check_retained_expression(argument_input, &local_report)
			if check_error == .Uncovered_Construct || check_error == .Unresolved {return false, .None}
			if check_error != .None {return false, check_error}
			#partial switch operand.mode {
			case .Constant, .Type, .Value, .Variable:
			case: return false, .None
			}
			checked.operand = operand
		}
		if append(&arguments, checked) != 1 {return false, .Allocation_Failed}
		argument, argument_error = syntax.next_sibling(input.tree, argument)
		if argument_error != .None {return false, .Invalid_Value}
	}
	if len(arguments) != len(record.parameters) {
		if named || header.diagnostic_report == nil {return false, .None}
		call := input
		call.node = id
		if error := retained_generic_record_arity_diagnostic(call, header.diagnostic_report, len(record.parameters), len(arguments)); error != .None {
			return false, error
		}
		header.diagnostic_recorded = true
		return false, .None
	}
	for argument in arguments {
		if argument.parameter < 0 || argument.parameter >= len(record.parameters) {return false, .None}
		if argument.symbolic {continue}
		parameter := record.parameters[argument.parameter]
		argument_input := input
		argument_input.node = argument.node
		if parameter.type == 0 {
			if argument.operand.mode != .Type {
				if header.diagnostic_report == nil {return false, .None}
				if error := retained_generic_record_value_argument_error(argument_input, argument.node, parameter.name, header.diagnostic_report); error != .None {
					return false, error
				}
				header.diagnostic_recorded = true
				return false, .None
			}
			data := (^Retained_Checker_Data)(input.checker)
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return false, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, argument.operand.type, &path, 0) {return false, .None}
		} else {
			if argument.operand.mode == .Type {
				if header.diagnostic_report == nil {return false, .None}
				data := (^Retained_Checker_Data)(input.checker)
				artifact, artifact_error := artifact_data(data.artifact)
				if artifact_error != .None {return false, artifact_error}
				path: [65]Type_ID
				if !retained_type_proven(artifact, argument.operand.type, &path, 0) {return false, .None}
				if error := retained_generic_record_value_type_argument_error(argument_input, argument.node, argument.operand.type, header.diagnostic_report); error != .None {
					return false, error
				}
				header.diagnostic_recorded = true
				return false, .None
			}
			_, value_error := retained_generic_value_argument(input, argument.node, parameter.type, true)
			if value_error == .Uncovered_Construct || value_error == .Unresolved {return false, .None}
			if value_error != .None {return false, value_error}
		}
	}
	return true, .None
}
