package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_enum_fields :: proc(input: Retained_Check_Input, fields: syntax.Node_ID, base: Type_ID, report: ^Uncovered_Report) -> (Type_ID, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	members, scope_error := artifact_scope(checker.artifact, input.scope, .Block)
	if scope_error != .None {return 0, scope_error}
	enum_type, enum_error := retained_enum_type(checker.artifact, members, base, input.description)
	if enum_error == .Invalid_Kind || enum_error == .Invalid_Type {
		return 0, retained_uncovered_node(input, report)
	}
	if enum_error != .None {return 0, enum_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return 0, .Invalid_Value}
	field, field_error := syntax.first_child(input.tree, fields)
	if field_error != .None {return 0, .Invalid_Value}
	for field != 0 {
		field_node, node_error := syntax.node(input.tree, field)
		if node_error != .None || field_node.kind != .Enum_Field {return 0, .Invalid_Value}
		name, name_error := syntax.first_child(input.tree, field)
		if name_error != .None || name == 0 {return 0, .Invalid_Value}
		name_node, name_node_error := syntax.node(input.tree, name)
		if name_node_error != .None {return 0, .Invalid_Value}
		if name_node.kind != .Identifier_Expression || name_node.span.end < name_node.span.start ||
		   name_node.span.end > u64(len(view.text)) {
			uncovered := input
			uncovered.node = field
			return 0, retained_uncovered_node(uncovered, report)
		}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		operator, operator_error := syntax.next_sibling(input.tree, name)
		if operator_error != .None {return 0, .Invalid_Value}
		value := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
		buffer: [64]u8
		implicit := operator == 0
		if implicit {
			artifact, artifact_error := artifact_data(checker.artifact)
			if artifact_error != .None {return 0, artifact_error}
			last := artifact.types[int(enum_type) - 1].enum_last
			if last != 0 {
				constant := artifact.constants[int(last) - 1]
				previous := Exact_Value{
					kind = .Integer,
					components = {{kind = .Integer, text = pool_text(artifact, constant.text_off, constant.text_len)}, {}, {}, {}},
				}
				one := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "1"}, {}, {}, {}}}
				incremented, increment_error := exact_binary(.Add, previous, one, {}, buffer[:], input.scratch)
				if increment_error != .None {return 0, increment_error}
				value = incremented
			}
		} else {
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			expression, expression_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || expression_error != .None || expression == 0 {
				return 0, .Invalid_Value
			}
			after, after_error := syntax.next_sibling(input.tree, expression)
			if after_error != .None || after != 0 {return 0, .Invalid_Value}
			expression_input := input
			expression_input.node = expression
			expression_input.scope = members
			expression_input.expected_type = 0
			operand, operand_error := check_retained_expression(expression_input, report)
			if operand_error != .None {return 0, operand_error}
			allowed, allowed_error := retained_enum_operand_allowed(checker.artifact, operand, base, enum_type)
			if allowed_error != .None {return 0, allowed_error}
			if !allowed {return 0, retained_uncovered_node(expression_input, report)}
			if operand.exact == 0 || u64(operand.exact) > u64(len(checker.values)) {return 0, .Invalid_Constant}
			value = checker.values[int(operand.exact) - 1].value
		}
		_, add_error := retained_enum_add(checker.artifact, enum_type, 0, spelling, value, implicit, name_node.span, input.description, input.scratch)
		if add_error == .Invalid_Value || add_error == .Invalid_Kind || add_error == .Overflow ||
		   add_error == .Truncates || add_error == .Too_Small {
			uncovered := input
			uncovered.node = field
			return 0, retained_uncovered_node(uncovered, report)
		}
		if add_error != .None {return 0, add_error}
		field, field_error = syntax.next_sibling(input.tree, field)
		if field_error != .None {return 0, .Invalid_Value}
	}
	if error := retained_enum_finish(checker.artifact, enum_type); error != .None {return 0, error}
	if input.named_enum_owner != 0 && input.node == input.named_enum_root {
		if error := retained_enum_complete_named(checker.artifact, enum_type, input.named_enum_owner); error != .None {
			return 0, error
		}
	}
	return enum_type, .None
}

@(private="package", require_results)
retained_enum_complete_named :: proc(artifact: Artifact, enum_type, owner: Type_ID) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if enum_type == 0 || u64(enum_type) > u64(len(data.types)) {return .Invalid_Type}
	info := data.types[int(enum_type) - 1]
	if info.kind != .Enum || !info.retained_enum || !info.enum_complete {return .Invalid_Type}
	if complete_error := artifact_complete_named(artifact, owner, enum_type); complete_error != .None {return complete_error}
	for &constant in data.constants {
		if constant.type == enum_type {constant.type = owner}
	}
	for &symbol in data.symbols {
		if symbol.scope == info.members && symbol.kind == .Constant && symbol.type == enum_type {
			symbol.type = owner
		}
	}
	return .None
}

@(private="package", require_results)
retained_enum_operand_allowed :: proc(artifact: Artifact, operand: Retained_Operand, base, enum_type: Type_ID) -> (bool, Error) {
	if operand.mode != .Constant || operand.type == 0 {return false, .None}
	if operand.type == enum_type {return true, .None}
	info, error := type_info(artifact, operand.type)
	if error != .None {return false, error}
	if info.kind == .Basic && info.basic.untyped != .Invalid {
		kind := info.basic.untyped
		return kind == .Integer || kind == .Rune || kind == .Float, .None
	}
	return types_equal(artifact, operand.type, base)
}
