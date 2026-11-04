package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Generic_Record_Parameter :: struct {
	name: string,
	span: source.Span,
	type: Type_ID,
}

@(private="package", require_results)
retained_generic_record_parameters :: proc(input: Retained_Check_Input, list: syntax.Node_ID, report: ^Uncovered_Report) -> ([dynamic]Retained_Generic_Record_Parameter, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return nil, .Invalid_Value}
	items, allocation_error := make([dynamic]Retained_Generic_Record_Parameter, 0, 4, input.scratch)
	if allocation_error != nil || cap(items) < 4 {delete(items); return nil, .Allocation_Failed}
	succeeded := false
	defer if !succeeded {delete(items)}
	part, part_error := syntax.first_child(input.tree, list)
	if part_error != .None {return nil, .Invalid_Value}
	if part == 0 {return nil, retained_uncovered_node(input, report)}
	name_style := 0
	for part != 0 {
		part_node, part_node_error := syntax.node(input.tree, part)
		if part_node_error != .None {return nil, .Invalid_Value}
		if part_node.kind != .Parameter_Declaration {return nil, retained_uncovered_node(input, report)}
		names, names_error := syntax.first_child(input.tree, part)
		if names_error != .None || names == 0 {return nil, .Invalid_Value}
		names_node, names_node_error := syntax.node(input.tree, names)
		if names_node_error != .None {return nil, .Invalid_Value}
		if names_node.kind != .Name_List {return nil, retained_uncovered_node(input, report)}
		colon, colon_error := syntax.next_sibling(input.tree, names)
		if colon_error != .None || colon == 0 {return nil, .Invalid_Value}
		colon_node, colon_node_error := syntax.node(input.tree, colon)
		if colon_node_error != .None || colon_node.kind != .Operator ||
		   u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return nil, .Invalid_Value}
		colon_token, colon_token_error := syntax.token(input.tree, colon_node.tokens.start)
		if colon_token_error != .None || colon_token.kind != .Colon || colon_token.span != colon_node.span {
			return nil, .Invalid_Value
		}
		type_name, type_name_error := syntax.next_sibling(input.tree, colon)
		if type_name_error != .None || type_name == 0 {return nil, .Invalid_Value}
		type_node, type_node_error := syntax.node(input.tree, type_name)
		after_type, after_type_error := syntax.next_sibling(input.tree, type_name)
		if type_node_error != .None || after_type_error != .None {return nil, .Invalid_Value}
		if after_type != 0 {return nil, retained_uncovered_node(input, report)}
		type_parameter := false
		if type_node.kind == .Identifier_Expression {
			if type_node.span.end < type_node.span.start || type_node.span.end > u64(len(view.text)) {
				return nil, .Invalid_Value
			}
			type_text := view.text[int(type_node.span.start):int(type_node.span.end)]
			if type_text == "typeid" {
				type_input := input
				type_input.node = type_name
				type_symbol, type_error := retained_lookup_checked(type_input, type_text, report)
				if type_error == .Unresolved {return nil, retained_uncovered_node(input, report)}
				if type_error != .None {return nil, type_error}
				type_operand, universe_error := retained_universe_operand(input.checker, type_symbol)
				if universe_error == .Unresolved {return nil, retained_uncovered_node(input, report)}
				if universe_error != .None {return nil, universe_error}
				basic, basic_error := retained_basic_info(data.artifact, type_operand.type)
				if basic_error == .Invalid_Kind {return nil, retained_uncovered_node(input, report)}
				if basic_error != .None {return nil, basic_error}
				type_parameter = type_operand.mode == .Type && basic.typed == .Typeid
			}
		}
		parameter_type := Type_ID(0)
		if !type_parameter {
			type_input := input
			type_input.node = type_name
			resolved_type, type_error := retained_resolve_type(type_input, report)
			if type_error != .None {return nil, type_error}
			parameter_type = resolved_type
			class, class_error := retained_value_class(data.artifact, parameter_type)
			if class_error == .Invalid_Kind {return nil, retained_uncovered_node(type_input, report)}
			if class_error != .None {return nil, class_error}
			if class == .String {
				basic, basic_error := retained_underlying_basic(data.artifact, parameter_type)
				if basic_error != .None {return nil, basic_error}
				if basic.typed != .String {return nil, retained_uncovered_node(type_input, report)}
			} else if class != .Integer && class != .Bool && class != .Float {
				return nil, retained_uncovered_node(type_input, report)
			}
		}
		name, name_error := syntax.first_child(input.tree, names)
		if name_error != .None || name == 0 {return nil, .Invalid_Value}
		for name != 0 {
			name_node, name_node_error := syntax.node(input.tree, name)
			if name_node_error != .None || name_node.span.end < name_node.span.start ||
			   name_node.span.end > u64(len(view.text)) {return nil, .Invalid_Value}
			style := 1
			if name_node.kind == .Polymorphic_Name {
				style = 2
				operator, operator_error := syntax.first_child(input.tree, name)
				if operator_error != .None || operator == 0 {return nil, .Invalid_Value}
				operator_node, operator_node_error := syntax.node(input.tree, operator)
				actual, actual_error := syntax.next_sibling(input.tree, operator)
				if operator_node_error != .None || operator_node.kind != .Operator || actual_error != .None || actual == 0 ||
				   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return nil, .Invalid_Value}
				token, token_error := syntax.token(input.tree, operator_node.tokens.start)
				after_actual, after_actual_error := syntax.next_sibling(input.tree, actual)
				if token_error != .None || token.kind != .Dollar || token.span != operator_node.span ||
				   after_actual_error != .None || after_actual != 0 {return nil, .Invalid_Value}
				name_node, name_node_error = syntax.node(input.tree, actual)
				if name_node_error != .None || name_node.span.end < name_node.span.start ||
				   name_node.span.end > u64(len(view.text)) {return nil, .Invalid_Value}
			}
			if name_node.kind != .Name || name_style != 0 && name_style != style {
				return nil, retained_uncovered_node(input, report)
			}
			name_style = style
			text := view.text[int(name_node.span.start):int(name_node.span.end)]
			if text == "" || text == "_" || text == "typeid" {return nil, retained_uncovered_node(input, report)}
			for previous in items {
				if previous.name == text {return nil, retained_uncovered_node(input, report)}
			}
			if len(items) == max(int) {return nil, .Too_Large}
			if reserve(&items, len(items) + 1) != nil {return nil, .Allocation_Failed}
			append(&items, Retained_Generic_Record_Parameter{text, name_node.span, parameter_type})
			name, name_error = syntax.next_sibling(input.tree, name)
			if name_error != .None {return nil, .Invalid_Value}
		}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return nil, .Invalid_Value}
	}
	succeeded = true
	return items, .None
}

@(private="package", require_results)
retained_generic_float_conversion_exact :: proc(input: Retained_Check_Input, original, converted: Retained_Operand) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	if original.exact == 0 || converted.exact == 0 ||
	   u64(original.exact) > u64(len(checker.values)) || u64(converted.exact) > u64(len(checker.values)) {
		return false, .Invalid_Value
	}
	before := checker.values[int(original.exact) - 1].value
	after := checker.values[int(converted.exact) - 1].value
	if after.kind != .Float {return false, .None}
	#partial switch before.kind {
	case .Float:
		return before.components[0].float == after.components[0].float, .None
	case .Integer, .Rational:
		buffer: [2048]u8
		text, error := const_float_to_rational(transmute(u64)after.components[0].float, 64, buffer[:], input.scratch)
		if error == .Invalid_Value {return false, .None}
		if error != .None {return false, error}
		comparison, compare_error := const_cmp(before.components[0].text, text, input.scratch)
		if compare_error != .None {return false, compare_error}
		return comparison == 0, .None
	case:
		return false, .None
	}
}
