package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Polymorphic_Syntax_Kind :: enum {
	Invalid,
	Type,
	Count,
	Value,
}

@(private="package")
Retained_Polymorphic_Syntax_Binding :: struct {
	name: string,
	span: source.Span,
	kind: Retained_Polymorphic_Syntax_Kind,
	type: Type_ID,
	count: u64,
	value: Retained_Operand,
}

@(private="package", require_results)
retained_generic_map_parts :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node_ID, Error) {
	operator, operator_error := syntax.first_child(tree, id)
	if operator_error != .None || operator == 0 {return 0, 0, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(tree, operator)
	parameters, parameters_error := syntax.next_sibling(tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 ||
	   parameters_error != .None || parameters == 0 {return 0, 0, .Invalid_Value}
	token, token_error := syntax.token(tree, operator_node.tokens.start)
	parameters_node, parameters_node_error := syntax.node(tree, parameters)
	value, value_error := syntax.next_sibling(tree, parameters)
	if token_error != .None || token.kind != .Kw_Map || token.span != operator_node.span ||
	   parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
	   value_error != .None || value == 0 {return 0, 0, .Invalid_Value}
	after, after_error := syntax.next_sibling(tree, value)
	key, key_error := syntax.first_child(tree, parameters)
	if after_error != .None || after != 0 || key_error != .None || key == 0 {return 0, 0, .Invalid_Value}
	after_key, after_key_error := syntax.next_sibling(tree, key)
	if after_key_error != .None || after_key != 0 {return 0, 0, .Invalid_Value}
	return key, value, .None
}

@(private="package", require_results)
retained_generic_syntax_name :: proc(input: Retained_Check_Input, id: syntax.Node_ID, allow_specialization := false) -> (string, source.Span, Error) {
	node, error := syntax.node(input.tree, id)
	if error != .None || node.kind != .Polymorphic_Type {return "", {}, .Invalid_Value}
	marker, marker_error := syntax.first_child(input.tree, id)
	if marker_error != .None || marker == 0 {return "", {}, .Invalid_Value}
	name, name_error := syntax.next_sibling(input.tree, marker)
	if name_error != .None || name == 0 {return "", {}, .Invalid_Value}
	after, after_error := syntax.next_sibling(input.tree, name)
	marker_node, marker_node_error := syntax.node(input.tree, marker)
	name_node, name_node_error := syntax.node(input.tree, name)
	view, view_error := source.view(input.snapshot)
	if after_error != .None || marker_node_error != .None || name_node_error != .None || view_error != .None ||
	   marker_node.kind != .Operator || name_node.kind != .Name ||
	   u64(marker_node.tokens.end) != u64(marker_node.tokens.start) + 1 ||
	   name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
	   name_node.span.end > u64(len(view.text)) {return "", {}, .Invalid_Value}
	token, token_error := syntax.token(input.tree, marker_node.tokens.start)
	if token_error != .None || token.kind != .Dollar || token.span != marker_node.span {return "", {}, .Invalid_Value}
	if after != 0 && !allow_specialization {return "", {}, .Uncovered_Construct}
	text := view.text[int(name_node.span.start):int(name_node.span.end)]
	if text == "" || text == "_" {return "", {}, .Uncovered_Construct}
	return text, name_node.span, .None
}

@(private="package", require_results)
retained_generic_syntax_binding :: proc(input: Retained_Check_Input, bindings: []Retained_Polymorphic_Syntax_Binding, count: ^int, binding: Retained_Polymorphic_Syntax_Binding) -> (bool, Error) {
	for previous in bindings[:count^] {
		if previous.name != binding.name {continue}
		if previous.kind != binding.kind {return false, .Uncovered_Construct}
		if binding.kind == .Count {return previous.count == binding.count, .None}
		if binding.kind == .Value {return false, .Uncovered_Construct}
		data := (^Retained_Checker_Data)(input.checker)
		return types_equal(data.artifact, previous.type, binding.type)
	}
	if count^ == len(bindings) {return false, .Too_Small}
	bindings[count^] = binding
	count^ += 1
	return true, .None
}

@(private="package", require_results)
retained_generic_syntax_identifier :: proc(input: Retained_Check_Input, id: syntax.Node_ID) -> (string, Error) {
	node, error := syntax.node(input.tree, id)
	view, view_error := source.view(input.snapshot)
	if error != .None || view_error != .None || node.kind != .Identifier_Expression ||
	   node.span.file != view.file || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
		return "", .Invalid_Value
	}
	return view.text[int(node.span.start):int(node.span.end)], .None
}

@(private="package", require_results)
retained_generic_syntax_count :: proc(input: Retained_Check_Input, id: syntax.Node_ID, actual: u64, bindings: []Retained_Polymorphic_Syntax_Binding, count: ^int, report: ^Uncovered_Report) -> (bool, Error) {
	inner, node, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return false, shape_error}
	if node.kind == .Polymorphic_Type {
		name, span, name_error := retained_generic_syntax_name(input, inner)
		if name_error != .None {return false, name_error}
		return retained_generic_syntax_binding(input, bindings, count, {name, span, .Count, 0, actual, {}})
	}
	if node.kind == .Identifier_Expression {
		name, name_error := retained_generic_syntax_identifier(input, inner)
		if name_error != .None {return false, name_error}
		for binding in bindings[:count^] {
			if binding.name != name {continue}
			if binding.kind == .Value {
				expected, known, count_error := retained_array_count(input, binding.value)
				if count_error != .None {return false, count_error}
				if !known || !retained_array_count_proven(expected) {return false, .Uncovered_Construct}
				return expected == actual, .None
			}
			if binding.kind != .Count {return false, .Uncovered_Construct}
			return binding.count == actual, .None
		}
	}
	expression := input
	expression.node, expression.expected_type, expression.diagnostics = inner, 0, nil
	value, value_error := check_retained_expression(expression, report)
	if value_error != .None {return false, value_error}
	expected, known, count_error := retained_array_count(expression, value)
	if count_error != .None {return false, count_error}
	if !known || !retained_array_count_proven(expected) {return false, .Uncovered_Construct}
	return expected == actual, .None
}

@(private="package", require_results)
retained_generic_syntax_record_value :: proc(input: Retained_Check_Input, id: syntax.Node_ID, stored: Retained_Generic_Argument, bindings: []Retained_Polymorphic_Syntax_Binding, count: ^int, report: ^Uncovered_Report) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	class, class_error := retained_value_class(data.artifact, stored.type)
	if class_error != .None || class != .Integer && class != .Bool && class != .Float && class != .String {
		return false, .Uncovered_Construct
	}
	exact, exact_error := retained_generic_exact(artifact, stored)
	if exact_error != .None {return false, exact_error}
	inner, node, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return false, shape_error}
	if node.kind == .Polymorphic_Type {
		name, span, name_error := retained_generic_syntax_name(input, inner)
		if name_error != .None {return false, name_error}
		exact_id, store_error := retained_store_exact(data, 0, exact)
		if store_error != .None {return false, store_error}
		return retained_generic_syntax_binding(input, bindings, count, {
			name = name, span = span, kind = .Value, value = {mode = .Constant, type = stored.type, exact = exact_id},
		})
	}
	if node.kind == .Identifier_Expression {
		name, name_error := retained_generic_syntax_identifier(input, inner)
		if name_error != .None {return false, name_error}
		for binding in bindings[:count^] {
			if binding.name != name {continue}
			if binding.kind == .Count {
				exact_id, store_error := retained_store_exact(data, 0, exact)
				if store_error != .None {return false, store_error}
				actual, known, count_error := retained_array_count(input, {mode = .Constant, type = stored.type, exact = exact_id})
				if count_error != .None {return false, count_error}
				if !known {return false, .Uncovered_Construct}
				return binding.count == actual, .None
			}
			if binding.kind != .Value {return false, .Uncovered_Construct}
			same, same_error := types_equal(data.artifact, binding.value.type, stored.type)
			if same_error != .None || !same {return same, same_error}
			if binding.value.exact == 0 || u64(binding.value.exact) > u64(len(data.values)) {return false, .Invalid_Value}
			return exact_compare(.Equal, data.values[int(binding.value.exact) - 1].value, exact, input.scratch)
		}
	}
	value, value_error := retained_generic_value_argument(input, inner, stored.type, true)
	if value_error != .None {return false, value_error}
	if value.exact == 0 || u64(value.exact) > u64(len(data.values)) {return false, .Invalid_Value}
	return exact_compare(.Equal, data.values[int(value.exact) - 1].value, exact, input.scratch)
}

@(private="package", require_results)
retained_generic_syntax_record :: proc(input: Retained_Check_Input, id: syntax.Node_ID, argument: Type_ID, bindings: []Retained_Polymorphic_Syntax_Binding, count: ^int, report: ^Uncovered_Report, depth: int) -> (bool, bool, Error) {
	callee, callee_error := syntax.first_child(input.tree, id)
	if callee_error != .None || callee == 0 {return false, false, .Invalid_Value}
	args, args_error := syntax.next_sibling(input.tree, callee)
	if args_error != .None || args == 0 {return false, false, .Invalid_Value}
	args_node, args_node_error := syntax.node(input.tree, args)
	after, after_error := syntax.next_sibling(input.tree, args)
	if args_node_error != .None || args_node.kind != .Argument_List || after_error != .None || after != 0 {
		return false, false, .Invalid_Value
	}
	callee_input := input
	callee_input.node, callee_input.expected_type, callee_input.diagnostics = callee, 0, nil
	operand, operand_error := check_retained_expression(callee_input, report)
	if operand_error != .None {return false, false, operand_error}
	if operand.mode != .Generic_Record || operand.generic_record_owner == 0 {return false, false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, true, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, argument, &path, 0) {return false, true, .Uncovered_Construct}
	current := argument
	instance_index := -1
	for _ in 0..=len(artifact.types) {
		canonical, canonical_error := type_identity(data.artifact, current)
		if canonical_error != .None {return false, true, canonical_error}
		for instance, index in artifact.generic_instances {
			if instance.kind == .Record && instance.type == canonical && instance.owner == operand.generic_record_owner {
				if instance.state != .Complete {return false, true, .Uncovered_Construct}
				instance_index = index
				break
			}
		}
		if instance_index >= 0 {break}
		info := artifact.types[int(canonical) - 1]
		if info.kind != .Distinct {return false, true, .None}
		if info.elem_a == 0 {return false, true, .Invalid_Type}
		current = info.elem_a
	}
	if instance_index < 0 {return false, true, .Dangling_Reference}
	instance := artifact.generic_instances[instance_index]
	if u64(instance.first) + u64(instance.count) > u64(len(artifact.generic_arguments)) {
		return false, true, .Dangling_Reference
	}
	part, part_error := syntax.first_child(input.tree, args)
	if part_error != .None {return false, true, .Invalid_Value}
	for i in 0..<int(instance.count) {
		if part == 0 {return false, true, .Uncovered_Construct}
		stored := artifact.generic_arguments[int(instance.first) + i]
		matched: bool
		match_error: Error
		if stored.mode == .Type {
			matched, match_error = retained_generic_syntax_match(input, part, stored.type, bindings, count, report, depth + 1)
		} else if stored.mode == .Constant {
			matched, match_error = retained_generic_syntax_record_value(input, part, stored, bindings, count, report)
		} else {
			return false, true, .Uncovered_Construct
		}
		if match_error != .None || !matched {return matched, true, match_error}
		part, part_error = syntax.next_sibling(input.tree, part)
		if part_error != .None {return false, true, .Invalid_Value}
	}
	if part != 0 {return false, true, .Uncovered_Construct}
	return true, true, .None
}

@(private="package", require_results)
retained_generic_syntax_match :: proc(input: Retained_Check_Input, id: syntax.Node_ID, argument: Type_ID, bindings: []Retained_Polymorphic_Syntax_Binding, count: ^int, report: ^Uncovered_Report, depth: int, array_kind := Type_Kind.Array) -> (bool, Error) {
	if depth >= 64 {return false, .Uncovered_Construct}
	node, error := syntax.node(input.tree, id)
	if error != .None {return false, .Invalid_Value}
	if array_kind == .SIMD && node.kind != .Array_Type && node.kind != .Type_Directive &&
	   node.kind != .Parenthesized_Expression && node.kind != .Type_Region {return false, .Uncovered_Construct}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	#partial switch node.kind {
	case .Parenthesized_Expression, .Type_Region:
		child, child_error := syntax.first_child(input.tree, id)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, child)
		if after_error != .None || after != 0 {return false, .Invalid_Value}
		return retained_generic_syntax_match(input, child, argument, bindings, count, report, depth + 1, array_kind)
	case .Type_Directive:
		hash, hash_error := syntax.first_child(input.tree, id)
		if hash_error != .None || hash == 0 {return false, .Invalid_Value}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name, name_error := syntax.next_sibling(input.tree, hash)
		if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 ||
		   u64(hash_node.tokens.end) != u64(hash_node.tokens.start) + 1 {return false, .Invalid_Value}
		token, token_error := syntax.token(input.tree, hash_node.tokens.start)
		name_node, name_node_error := syntax.node(input.tree, name)
		value, value_error := syntax.next_sibling(input.tree, name)
		view, view_error := source.view(input.snapshot)
		if token_error != .None || token.kind != .Hash || token.span != hash_node.span ||
		   name_node_error != .None || name_node.kind != .Name || value_error != .None || value == 0 ||
		   view_error != .None || name_node.span.file != view.file || name_node.span.end < name_node.span.start ||
		   name_node.span.end > u64(len(view.text)) {return false, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, value)
		if after_error != .None || after != 0 {return false, .Invalid_Value}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if spelling == "simd" {
			return retained_generic_syntax_match(input, value, argument, bindings, count, report, depth + 1, .SIMD)
		}
		if array_kind == .SIMD {return false, .Uncovered_Construct}
	case .Polymorphic_Type:
		name, span, name_error := retained_generic_syntax_name(input, id, true)
		if name_error != .None {return false, name_error}
		actual, actual_error := retained_default_type(data.artifact, argument)
		if actual_error != .None {return false, actual_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, actual, &path, 0) {return false, .Uncovered_Construct}
		marker, _ := syntax.first_child(input.tree, id)
		name_id, _ := syntax.next_sibling(input.tree, marker)
		slash, slash_error := syntax.next_sibling(input.tree, name_id)
		if slash_error != .None {return false, .Invalid_Value}
		if slash != 0 {
			slash_node, slash_node_error := syntax.node(input.tree, slash)
			specialization, specialization_error := syntax.next_sibling(input.tree, slash)
			if slash_node_error != .None || slash_node.kind != .Operator ||
			   u64(slash_node.tokens.end) != u64(slash_node.tokens.start) + 1 ||
			   specialization_error != .None || specialization == 0 {return false, .Invalid_Value}
			token, token_error := syntax.token(input.tree, slash_node.tokens.start)
			after, after_error := syntax.next_sibling(input.tree, specialization)
			if token_error != .None || token.kind != .Divide || token.span != slash_node.span ||
			   after_error != .None || after != 0 {return false, .Invalid_Value}
			shape_id := specialization
			shape: syntax.Node
			for _ in 0..<64 {
				current_shape, shape_error := syntax.node(input.tree, shape_id)
				if shape_error != .None {return false, .Invalid_Value}
				shape = current_shape
				if shape.kind != .Parenthesized_Expression && shape.kind != .Type_Region {break}
				child, child_error := syntax.first_child(input.tree, shape_id)
				if child_error != .None || child == 0 {return false, .Invalid_Value}
				after_child, after_child_error := syntax.next_sibling(input.tree, child)
				if after_child_error != .None || after_child != 0 {return false, .Invalid_Value}
				shape_id = child
			}
			base := actual
			if shape.kind == .Slice_Type {
				base_error: Error
				base, base_error = retained_underlying_type(data.artifact, actual)
				if base_error != .None {return false, base_error}
			} else if shape.kind == .Identifier_Expression {
				constraint_name, constraint_name_error := retained_generic_syntax_identifier(input, shape_id)
				if constraint_name_error != .None {return false, constraint_name_error}
				constraint := Type_ID(0)
				for binding in bindings[:count^] {
					if binding.name != constraint_name {continue}
					if binding.kind != .Type {return false, .Uncovered_Construct}
					constraint = binding.type
					break
				}
				if constraint == 0 {
					nested := input
					nested.node, nested.expected_type, nested.diagnostics = shape_id, 0, nil
					resolve_constraint_error: Error
					constraint, resolve_constraint_error = retained_resolve_type(nested, report)
					if resolve_constraint_error != .None {return false, resolve_constraint_error}
				}
				if !retained_type_proven(artifact, constraint, &path, 0) {return false, .Uncovered_Construct}
				constraint_base, constraint_error := retained_underlying_type(data.artifact, constraint)
				actual_base, actual_base_error := retained_underlying_type(data.artifact, actual)
				if constraint_error != .None {return false, constraint_error}
				if actual_base_error != .None {return false, actual_base_error}
				constraint_info, constraint_info_error := type_info(data.artifact, constraint_base)
				if constraint_info_error != .None {return false, constraint_info_error}
				if constraint_info.kind != .Basic {
					return false, .Uncovered_Construct
				}
				matched, match_error := types_equal(data.artifact, constraint_base, actual_base)
				if match_error != .None || !matched {return matched, match_error}
				return retained_generic_syntax_binding(input, bindings, count, {name, span, .Type, actual, 0, {}})
			} else if shape.kind != .Call_Expression {
				return false, .Uncovered_Construct
			}
			matched, match_error := retained_generic_syntax_match(input, specialization, base, bindings, count, report, depth + 1)
			if match_error != .None || !matched {return matched, match_error}
		}
		return retained_generic_syntax_binding(input, bindings, count, {name, span, .Type, actual, 0, {}})
	case .Identifier_Expression:
		name, name_error := retained_generic_syntax_identifier(input, id)
		if name_error != .None {return false, name_error}
		for binding in bindings[:count^] {
			if binding.name != name {continue}
			if binding.kind != .Type {return false, .Uncovered_Construct}
			return types_equal(data.artifact, binding.type, argument)
		}
	case .Call_Expression:
		matched, handled, match_error := retained_generic_syntax_record(input, id, argument, bindings, count, report, depth)
		if handled || match_error != .None {return matched, match_error}
	case .Pointer_Type:
		operator, operator_error := syntax.first_child(input.tree, id)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		element, element_error := syntax.next_sibling(input.tree, operator)
		if operator_node_error != .None || operator_node.kind != .Operator ||
		   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 ||
		   element_error != .None || element == 0 {return false, .Invalid_Value}
		token, token_error := syntax.token(input.tree, operator_node.tokens.start)
		after, after_error := syntax.next_sibling(input.tree, element)
		if token_error != .None || token.kind != .Pointer || token.span != operator_node.span ||
		   after_error != .None || after != 0 {return false, .Invalid_Value}
		path: [65]Type_ID
		if !retained_type_proven(artifact, argument, &path, 0) {return false, .Uncovered_Construct}
		actual, actual_error := type_identity(data.artifact, argument)
		if actual_error != .None {return false, actual_error}
		info := artifact.types[int(actual) - 1]
		if info.kind != .Pointer && info.kind != .Multi_Pointer {return false, .Uncovered_Construct}
		return retained_generic_syntax_match(input, element, info.elem_a, bindings, count, report, depth + 1)
	case .Map_Type:
		key, value, parts_error := retained_generic_map_parts(input.tree, id)
		if parts_error != .None {return false, parts_error}
		path: [65]Type_ID
		if !retained_type_proven(artifact, argument, &path, 0) {return false, .Uncovered_Construct}
		actual, actual_error := type_identity(data.artifact, argument)
		if actual_error != .None {return false, actual_error}
		info := artifact.types[int(actual) - 1]
		if info.kind != .Map {return false, .Uncovered_Construct}
		matched, match_error := retained_generic_syntax_match(input, key, info.elem_a, bindings, count, report, depth + 1)
		if match_error != .None || !matched {return matched, match_error}
		return retained_generic_syntax_match(input, value, info.elem_b, bindings, count, report, depth + 1)
	case .Array_Type:
		parameters, parameters_error := syntax.first_child(input.tree, id)
		if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
		parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
		element, element_error := syntax.next_sibling(input.tree, parameters)
		if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
		   element_error != .None || element == 0 {return false, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, element)
		if after_error != .None || after != 0 {return false, .Invalid_Value}
		dimension, dimension_error := syntax.first_child(input.tree, parameters)
		if dimension_error != .None || dimension == 0 {return false, .Invalid_Value}
		after_dimension, after_dimension_error := syntax.next_sibling(input.tree, dimension)
		if after_dimension_error != .None || after_dimension != 0 {return false, .Invalid_Value}
		path: [65]Type_ID
		if !retained_type_proven(artifact, argument, &path, 0) {return false, .Uncovered_Construct}
		actual, actual_error := type_identity(data.artifact, argument)
		if actual_error != .None {return false, actual_error}
		info := artifact.types[int(actual) - 1]
		if info.kind != array_kind {return false, .Uncovered_Construct}
		matched, binding_error := retained_generic_syntax_count(input, dimension, info.count, bindings, count, report)
		if binding_error != .None || !matched {return matched, binding_error}
		return retained_generic_syntax_match(input, element, info.elem_a, bindings, count, report, depth + 1)
	case .Slice_Type:
		parameters, parameters_error := syntax.first_child(input.tree, id)
		if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
		parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
		marker, marker_error := syntax.first_child(input.tree, parameters)
		element, element_error := syntax.next_sibling(input.tree, parameters)
		if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
		   marker_error != .None || marker != 0 || element_error != .None || element == 0 {
			return false, .Invalid_Value
		}
		after, after_error := syntax.next_sibling(input.tree, element)
		if after_error != .None || after != 0 {return false, .Invalid_Value}
		path: [65]Type_ID
		if !retained_type_proven(artifact, argument, &path, 0) {return false, .Uncovered_Construct}
		actual, actual_error := type_identity(data.artifact, argument)
		if actual_error != .None {return false, actual_error}
		info := artifact.types[int(actual) - 1]
		if info.kind != .Slice {return false, .Uncovered_Construct}
		return retained_generic_syntax_match(input, element, info.elem_a, bindings, count, report, depth + 1)
	case .Matrix_Type:
		operator, operator_error := syntax.first_child(input.tree, id)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		parameters, parameters_error := syntax.next_sibling(input.tree, operator)
		if operator_node_error != .None || operator_node.kind != .Operator || parameters_error != .None ||
		   parameters == 0 || u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {
			return false, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, operator_node.tokens.start)
		if token_error != .None || token.kind != .Kw_Matrix || token.span != operator_node.span {return false, .Invalid_Value}
		parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
		element, element_error := syntax.next_sibling(input.tree, parameters)
		if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
		   element_error != .None || element == 0 {return false, .Invalid_Value}
		after_element, after_element_error := syntax.next_sibling(input.tree, element)
		rows, rows_error := syntax.first_child(input.tree, parameters)
		if after_element_error != .None || after_element != 0 || rows_error != .None || rows == 0 {
			return false, .Invalid_Value
		}
		comma, comma_error := syntax.next_sibling(input.tree, rows)
		if comma_error != .None || comma == 0 {return false, .Invalid_Value}
		comma_node, comma_node_error := syntax.node(input.tree, comma)
		columns, columns_error := syntax.next_sibling(input.tree, comma)
		if comma_node_error != .None || comma_node.kind != .Operator || columns_error != .None ||
		   columns == 0 || u64(comma_node.tokens.end) != u64(comma_node.tokens.start) + 1 {
			return false, .Invalid_Value
		}
		comma_token, comma_token_error := syntax.token(input.tree, comma_node.tokens.start)
		after_columns, after_columns_error := syntax.next_sibling(input.tree, columns)
		if comma_token_error != .None || comma_token.kind != .Comma || comma_token.span != comma_node.span ||
		   after_columns_error != .None || after_columns != 0 {return false, .Invalid_Value}
		path: [65]Type_ID
		if !retained_type_proven(artifact, argument, &path, 0) {return false, .Uncovered_Construct}
		actual, actual_error := type_identity(data.artifact, argument)
		if actual_error != .None {return false, actual_error}
		info := artifact.types[int(actual) - 1]
		if info.kind != .Matrix {return false, .Uncovered_Construct}
		matched, match_error := retained_generic_syntax_count(input, rows, info.rows, bindings, count, report)
		if match_error != .None || !matched {return matched, match_error}
		matched, match_error = retained_generic_syntax_count(input, columns, info.cols, bindings, count, report)
		if match_error != .None || !matched {return matched, match_error}
		return retained_generic_syntax_match(input, element, info.elem_a, bindings, count, report, depth + 1)
	}
	nested := input
	nested.node, nested.expected_type, nested.diagnostics = id, 0, nil
	resolved, resolve_error := retained_resolve_type(nested, report)
	if resolve_error != .None {return false, resolve_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, resolved, &path, 0) ||
	   !retained_type_proven(artifact, argument, &path, 0) {return false, .Uncovered_Construct}
	_, obligations_known := retained_generic_self_cycle(nested, artifact, resolved, 0, &path, 0)
	if !obligations_known {return false, .Uncovered_Construct}
	return types_equal(data.artifact, resolved, argument)
}

@(private="package", require_results)
retained_deduce_polymorphic_syntax :: proc(input: Retained_Check_Input, pattern: syntax.Node_ID, argument: Type_ID, bindings: []Retained_Polymorphic_Syntax_Binding, binding_count: ^int, report: ^Uncovered_Report) -> (bool, Error) {
	if binding_count == nil || binding_count^ < 0 || binding_count^ > len(bindings) {return false, .Invalid_Value}
	pattern_input := input
	pattern_input.node = pattern
	if _, error := retained_check_node(pattern_input, report); error != .None {return false, error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	if argument == 0 || u64(argument) > u64(len(artifact.types)) {return false, .Invalid_Type}
	for binding, index in bindings[:binding_count^] {
		if binding.name == "" || binding.kind != .Type && binding.kind != .Count && binding.kind != .Value {
			return false, .Invalid_Value
		}
		for earlier in bindings[:index] {
			if earlier.name == binding.name {return false, .Invalid_Value}
		}
		if binding.kind == .Count {
			if binding.type != 0 || !retained_array_count_proven(binding.count) {return false, .Invalid_Value}
		} else if binding.kind == .Value {
			if binding.type != 0 || binding.count != 0 || binding.value.mode != .Constant ||
			   binding.value.exact == 0 || u64(binding.value.exact) > u64(len(data.values)) {
				return false, .Invalid_Value
			}
			path: [65]Type_ID
			if !retained_type_proven(artifact, binding.value.type, &path, 0) {return false, .Invalid_Type}
			class, class_error := retained_value_class(data.artifact, binding.value.type)
			if class_error != .None || class != .Integer && class != .Bool && class != .Float && class != .String {
				return false, .Invalid_Type
			}
		} else {
			path: [65]Type_ID
			if binding.count != 0 || !retained_type_proven(artifact, binding.type, &path, 0) {return false, .Invalid_Type}
		}
	}
	work := make([]Retained_Polymorphic_Syntax_Binding, len(bindings), input.scratch)
	if len(bindings) > 0 && work == nil {return false, .Allocation_Failed}
	defer delete(work, input.scratch)
	copy(work, bindings[:binding_count^])
	next := binding_count^
	matched, error := retained_generic_syntax_match(input, pattern, argument, work, &next, report, 0)
	if error == .None && matched {
		copy(bindings, work[:next])
		binding_count^ = next
	}
	return matched, error
}
