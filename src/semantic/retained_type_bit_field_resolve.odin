package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package", require_results)
retained_bit_field_fields :: proc(input: Retained_Check_Input, fields: syntax.Node_ID, backing: Type_ID, report: ^Uncovered_Report) -> (Type_ID, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if !retained_bit_field_backing_proven(artifact, backing) {
		path: [65]Type_ID
		if input.diagnostics == nil || !retained_type_proven(artifact, backing, &path, 0) {
			return 0, retained_uncovered_node(input, report)
		}
		operator, operator_error := syntax.first_child(input.tree, input.node)
		if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
		backing_node, backing_error := syntax.next_sibling(input.tree, operator)
		if backing_error != .None || backing_node == 0 {return 0, .Invalid_Value}
		part, part_error := syntax.node(input.tree, backing_node)
		if part_error != .None {return 0, .Invalid_Value}
		record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM066", severity = .Error, primary = part.span,
			message = "Backing type for a bit_field must be an integer or an array of an integer",
		})
		if record_error != .None {return 0, record_error}
		members, scope_error := artifact_scope(checker.artifact, 0, .Block)
		if scope_error != .None {return 0, scope_error}
		return append_type(artifact, Type_Info{kind = .Bit_Field, elem_a = backing, members = members})
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return 0, .Invalid_Value}
	scope, scope_error := artifact_scope(checker.artifact, input.scope, .Block)
	if scope_error != .None {return 0, scope_error}
	items := make([dynamic]Retained_Bit_Field, 0, 0, input.scratch)
	defer delete(items)
	tags := make([dynamic]string, 0, 0, input.scratch)
	buffers := make([dynamic][]u8, 0, 0, input.scratch)
	defer {
		for buffer in buffers {delete(buffer, input.scratch)}
		delete(buffers)
		delete(tags)
	}
	field, field_error := syntax.first_child(input.tree, fields)
	if field_error != .None {return 0, .Invalid_Value}
	for field != 0 {
		uncovered := input
		uncovered.node = field
		field_node, node_error := syntax.node(input.tree, field)
		if node_error != .None || field_node.kind != .Bit_Field_Declaration {return 0, .Invalid_Value}
		names, names_error := syntax.first_child(input.tree, field)
		if names_error != .None || names == 0 {return 0, .Invalid_Value}
		names_node, names_node_error := syntax.node(input.tree, names)
		if names_node_error != .None {return 0, .Invalid_Value}
		if names_node.kind != .Name_List {return 0, retained_uncovered_node(uncovered, report)}
		name, name_error := syntax.first_child(input.tree, names)
		if name_error != .None || name == 0 {return 0, .Invalid_Value}
		name_node, name_node_error := syntax.node(input.tree, name)
		after_name, after_name_error := syntax.next_sibling(input.tree, name)
		if name_node_error != .None || after_name_error != .None {return 0, .Invalid_Value}
		if name_node.kind != .Name || after_name != 0 || name_node.span.end < name_node.span.start ||
		   name_node.span.end > u64(len(view.text)) {return 0, retained_uncovered_node(uncovered, report)}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		colon, colon_error := syntax.next_sibling(input.tree, names)
		if colon_error != .None || colon == 0 {return 0, .Invalid_Value}
		colon_node, colon_node_error := syntax.node(input.tree, colon)
		type_node, type_error := syntax.next_sibling(input.tree, colon)
		if colon_node_error != .None || colon_node.kind != .Operator || type_error != .None || type_node == 0 {
			return 0, .Invalid_Value
		}
		operator, operator_error := syntax.next_sibling(input.tree, type_node)
		if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		width, width_error := syntax.next_sibling(input.tree, operator)
		if operator_node_error != .None || operator_node.kind != .Operator || width_error != .None || width == 0 {
			return 0, .Invalid_Value
		}
		width_node, width_node_error := syntax.node(input.tree, width)
		after_width, after_width_error := syntax.next_sibling(input.tree, width)
		if width_node_error != .None || after_width_error != .None {return 0, .Invalid_Value}
		if width_node.kind != .Bit_Width {return 0, retained_uncovered_node(uncovered, report)}
		if after_width != 0 {
			tag_node, tag_node_error := syntax.node(input.tree, after_width)
			after_tag, after_tag_error := syntax.next_sibling(input.tree, after_width)
			if tag_node_error != .None || after_tag_error != .None {return 0, .Invalid_Value}
			if tag_node.kind != .Literal_Expression || after_tag != 0 {
				return 0, retained_uncovered_node(uncovered, report)
			}
		}
		expression, expression_error := syntax.first_child(input.tree, width)
		if expression_error != .None || expression == 0 {return 0, .Invalid_Value}
		after_expression, after_expression_error := syntax.next_sibling(input.tree, expression)
		expression_node, expression_node_error := syntax.node(input.tree, expression)
		if after_expression_error != .None || after_expression != 0 || expression_node_error != .None {return 0, .Invalid_Value}
		if expression_node.kind == .Binary_Expression {
			left, left_error := syntax.first_child(input.tree, expression)
			binary_operator, binary_error := syntax.next_sibling(input.tree, left)
			if left_error != .None || binary_error != .None || binary_operator == 0 {return 0, .Invalid_Value}
			binary_node, binary_node_error := syntax.node(input.tree, binary_operator)
			if binary_node_error != .None || binary_node.kind != .Operator {return 0, .Invalid_Value}
			token, token_error := syntax.token(input.tree, binary_node.tokens.start)
			if token_error != .None {return 0, .Invalid_Value}
			if token.kind == .Or {return 0, retained_uncovered_node(uncovered, report)}
		}
		field_input := input
		field_input.scope = scope
		field_input.node = type_node
		field_type, field_type_error := retained_resolve_type(field_input, report)
		if field_type_error != .None {return 0, field_type_error}
		field_input.node = expression
		field_input.expected_type = 0
		operand, operand_error := check_retained_expression(field_input, report)
		if operand_error != .None {return 0, operand_error}
		bits, covered, bits_error := retained_array_count(field_input, operand)
		if bits_error != .None {return 0, bits_error}
		if !covered {return 0, retained_uncovered_node(field_input, report)}
		buffer, tag_length, tag_error := retained_field_tag_decode(input, after_width, report)
		if tag_error != .None {return 0, tag_error}
		if reserve(&items, len(items) + 1) != nil || reserve(&tags, len(tags) + 1) != nil ||
		   reserve(&buffers, len(buffers) + 1) != nil {
			delete(buffer, input.scratch)
			return 0, .Allocation_Failed
		}
		append(&items, Retained_Bit_Field{spelling, field_type, bits, name_node.span})
		append(&buffers, buffer)
		append(&tags, string(buffer[:tag_length]))
		_, symbol_error := artifact_symbol(checker.artifact, spelling, scope, .Variable, field_type, false, name_node.span)
		if symbol_error != .None {return 0, symbol_error}
		field, field_error = syntax.next_sibling(input.tree, field)
		if field_error != .None {return 0, .Invalid_Value}
	}
	id, error := retained_bit_field_type(checker.artifact, backing, items[:], input.description, tags[:])
	if error == .Invalid_Kind || error == .Invalid_Type || error == .Invalid_Value || error == .Overflow {
		return 0, retained_uncovered_node(input, report)
	}
	return id, error
}
