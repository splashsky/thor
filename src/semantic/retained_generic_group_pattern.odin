package semantic

import "../syntax"
import "../source"

@(private="package")
Retained_Group_Pattern_Kind :: enum {
	Generic,
	Unknown,
	Pointer,
	Multi_Pointer,
	Slice,
	Dynamic_Array,
	Array,
	Fixed_Dynamic_Array,
	Map,
	SOA_Array,
	SOA_Slice,
	SOA_Dynamic,
	Concrete,
}

@(private="package")
Retained_Group_Pattern_Node :: struct {
	kind: Retained_Group_Pattern_Kind,
	child: int,
	type: Type_ID,
	count: u64,
	key: int,
}

@(private="package")
Retained_Group_Pattern_Binding :: struct {
	name: string,
	node: int,
}

@(private="package")
Retained_Group_Pattern :: struct {
	nodes: [dynamic]Retained_Group_Pattern_Node,
	bindings: [dynamic]Retained_Group_Pattern_Binding,
	parameters: [dynamic]int,
}

@(private="package", require_results)
retained_group_pattern_append :: proc(pattern: ^Retained_Group_Pattern, node: Retained_Group_Pattern_Node) -> (int, Error) {
	if len(pattern.nodes) == max(int) {return 0, .Too_Large}
	if reserve(&pattern.nodes, len(pattern.nodes) + 1) != nil {return 0, .Allocation_Failed}
	append(&pattern.nodes, node)
	return len(pattern.nodes), .None
}

@(private="package", require_results)
retained_group_pattern_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, pattern: ^Retained_Group_Pattern, depth: int) -> (int, Error) {
	if depth >= 64 {return 0, .Uncovered_Construct}
	inner, node, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return 0, shape_error}
	#partial switch node.kind {
	case .Polymorphic_Type:
		name, _, name_error := retained_generic_syntax_name(input, inner, true)
		if name_error != .None {return 0, name_error}
		marker, marker_error := syntax.first_child(input.tree, inner)
		name_node, name_node_error := syntax.next_sibling(input.tree, marker)
		slash, slash_error := syntax.next_sibling(input.tree, name_node)
		if marker_error != .None || name_node_error != .None || slash_error != .None {return 0, .Invalid_Value}
		child := 0
		if slash != 0 {
			specialization, specialization_error := syntax.next_sibling(input.tree, slash)
			if specialization_error != .None || specialization == 0 {return 0, .Invalid_Value}
			child_pattern, child_error := retained_group_pattern_type(input, specialization, pattern, depth + 1)
			if child_error != .None {return 0, child_error}
			child = child_pattern
		}
		index, append_error := retained_group_pattern_append(pattern, {.Generic, child, 0, 0, 0})
		if append_error != .None {return 0, append_error}
		if len(pattern.bindings) == max(int) {return 0, .Too_Large}
		if reserve(&pattern.bindings, len(pattern.bindings) + 1) != nil {return 0, .Allocation_Failed}
		append(&pattern.bindings, Retained_Group_Pattern_Binding{name, index})
		return index, .None
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Dynamic_Array_Type:
		element, element_error := retained_generic_prefix_type_element(input.tree, inner, node.kind)
		if element_error != .None {return 0, element_error}
		child, child_error := retained_group_pattern_type(input, element, pattern, depth + 1)
		if child_error != .None {return 0, child_error}
		kind := Retained_Group_Pattern_Kind.Pointer
		if node.kind == .Multi_Pointer_Type {kind = .Multi_Pointer}
		if node.kind == .Slice_Type {kind = .Slice}
		if node.kind == .Dynamic_Array_Type {kind = .Dynamic_Array}
		return retained_group_pattern_append(pattern, {kind, child, 0, 0, 0})
	case .Array_Type, .Fixed_Dynamic_Array_Type:
		count_node, element, parts_error := retained_generic_array_parts(input.tree, inner, node.kind)
		if parts_error != .None {return 0, parts_error}
		count, count_error := retained_group_pattern_count(input, count_node, pattern, depth + 1)
		if count_error != .None {return 0, count_error}
		child, child_error := retained_group_pattern_type(input, element, pattern, depth + 1)
		if child_error != .None {return 0, child_error}
		kind := Retained_Group_Pattern_Kind.Array
		if node.kind == .Fixed_Dynamic_Array_Type {kind = .Fixed_Dynamic_Array}
		return retained_group_pattern_append(pattern, {kind, child, 0, count, 0})
	case .Map_Type:
		key, value, parts_error := retained_generic_map_parts(input.tree, inner)
		if parts_error != .None {return 0, parts_error}
		key_pattern, key_error := retained_group_pattern_type(input, key, pattern, depth + 1)
		if key_error != .None {return 0, key_error}
		value_pattern, value_error := retained_group_pattern_type(input, value, pattern, depth + 1)
		if value_error != .None {return 0, value_error}
		return retained_group_pattern_append(pattern, {.Map, value_pattern, 0, 0, key_pattern})
	case .Type_Directive:
		hash, hash_error := syntax.first_child(input.tree, inner)
		name, name_error := syntax.next_sibling(input.tree, hash)
		value, value_error := syntax.next_sibling(input.tree, name)
		if hash_error != .None || name_error != .None || value_error != .None || hash == 0 || name == 0 || value == 0 {
			return 0, .Invalid_Value
		}
		name_node, name_node_error := syntax.node(input.tree, name)
		view, view_error := source.view(input.snapshot)
		if name_node_error != .None || name_node.kind != .Name || view_error != .None ||
		   source.validate_span(input.snapshot, name_node.span) != .None {return 0, .Invalid_Value}
		if view.text[int(name_node.span.start):int(name_node.span.end)] != "soa" {
			return 0, .Uncovered_Construct
		}
		container, container_error := retained_group_pattern_type(input, value, pattern, depth + 1)
		if container_error != .None {return 0, container_error}
		info := pattern.nodes[container - 1]
		kind := Retained_Group_Pattern_Kind.SOA_Array
		#partial switch info.kind {
		case .Array: kind = .SOA_Array
		case .Slice: kind = .SOA_Slice
		case .Dynamic_Array: kind = .SOA_Dynamic
		case: return 0, .Uncovered_Construct
		}
		polymorphic, polymorphic_error := retained_group_pattern_polymorphic(pattern, info.child)
		if polymorphic_error != .None {return 0, polymorphic_error}
		if !polymorphic {return 0, .Uncovered_Construct}
		return retained_group_pattern_append(pattern, {kind, info.child, 0, 0, 0})
	case .Identifier_Expression:
		name, name_error := retained_generic_syntax_identifier(input, inner)
		if name_error != .None {return 0, name_error}
		for binding in pattern.bindings {
			if binding.name == name {return binding.node, .None}
		}
		nested := input
		nested.node, nested.expected_type, nested.diagnostics = inner, 0, nil
		report: Uncovered_Report
		type, type_error := retained_resolve_type(nested, &report)
		if type_error != .None {return 0, type_error}
		return retained_group_pattern_append(pattern, {.Concrete, 0, type, 0, 0})
	case .Call_Expression:
		return retained_group_pattern_record(input, inner, pattern, depth + 1)
	case:
		return 0, .Uncovered_Construct
	}
}

@(private="package", require_results)
retained_group_pattern_record :: proc(input: Retained_Check_Input, id: syntax.Node_ID, pattern: ^Retained_Group_Pattern, depth: int) -> (int, Error) {
	callee, callee_error := syntax.first_child(input.tree, id)
	arguments, arguments_error := syntax.next_sibling(input.tree, callee)
	if callee_error != .None || arguments_error != .None || callee == 0 || arguments == 0 {return 0, .Invalid_Value}
	argument_list, list_error := syntax.node(input.tree, arguments)
	after, after_error := syntax.next_sibling(input.tree, arguments)
	if list_error != .None || argument_list.kind != .Argument_List || after_error != .None || after != 0 {
		return 0, .Invalid_Value
	}
	nested := input
	nested.node, nested.expected_type, nested.diagnostics, nested.retention_owner = callee, 0, nil, 0
	report: Uncovered_Report
	operand, operand_error := check_retained_expression(nested, &report)
	if operand_error != .None {return 0, operand_error}
	if operand.mode != .Generic_Record || operand.generic_record_owner == 0 {return 0, .Uncovered_Construct}
	record, recognized, record_error := retained_generic_record_declaration(nested, operand.generic_record_owner, &report)
	if record_error != .None {return 0, record_error}
	if !recognized {return 0, .Uncovered_Construct}
	defer delete(record.parameters)
	seen := make([]bool, len(record.parameters), input.scratch)
	if len(record.parameters) != 0 && seen == nil {return 0, .Allocation_Failed}
	defer delete(seen, input.scratch)
	position, count := 0, 0
	named := false
	for argument, argument_error := syntax.first_child(input.tree, arguments); argument != 0; {
		if argument_error != .None {return 0, .Invalid_Value}
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return 0, .Invalid_Value}
		value, parameter := argument, position
		if node.kind == .Named_Argument {
			named = true
			name, named_value, name_error := retained_named_call_argument(input, argument)
			if name_error != .None {return 0, name_error}
			value, parameter = named_value, -1
			for item, i in record.parameters {
				if item.name == name {parameter = i; break}
			}
		} else {
			if named {return 0, .Uncovered_Construct}
			position += 1
		}
		if parameter < 0 || parameter >= len(record.parameters) || seen[parameter] {return 0, .Uncovered_Construct}
		seen[parameter] = true
		if record.parameters[parameter].type == 0 {
			_, type_error := retained_group_pattern_type(input, value, pattern, depth)
			if type_error != .None {return 0, type_error}
		}
		count += 1
		argument, argument_error = syntax.next_sibling(input.tree, argument)
		if argument_error != .None {return 0, .Invalid_Value}
	}
	if count != len(record.parameters) {return 0, .Uncovered_Construct}
	return retained_group_pattern_append(pattern, {.Unknown, 0, 0, 0, 0})
}

@(private="package", require_results)
retained_group_pattern_count :: proc(input: Retained_Check_Input, id: syntax.Node_ID, pattern: ^Retained_Group_Pattern, depth: int) -> (u64, Error) {
	inner, node, node_error := retained_builtin_unparen(input.tree, id)
	if node_error != .None {return 0, node_error}
	if node.kind == .Polymorphic_Type {
		_, type_error := retained_group_pattern_type(input, inner, pattern, depth)
		return 0, type_error
	}
	if node.kind == .Identifier_Expression {
		name, name_error := retained_generic_syntax_identifier(input, inner)
		if name_error != .None {return 0, name_error}
		for binding in pattern.bindings {
			if binding.name == name {return 0, .None}
		}
	}
	nested := input
	nested.node, nested.expected_type, nested.diagnostics = inner, 0, nil
	report: Uncovered_Report
	value, value_error := check_retained_expression(nested, &report)
	if value_error != .None {return 0, value_error}
	count, known, count_error := retained_array_count(nested, value)
	if count_error != .None {return 0, count_error}
	if !known || !retained_array_count_proven(count) {return 0, .Uncovered_Construct}
	return count, .None
}

@(private="package", require_results)
retained_group_pattern_polymorphic :: proc(pattern: ^Retained_Group_Pattern, id: int) -> (bool, Error) {
	current := id
	for _ in 0..<64 {
		if current <= 0 || current > len(pattern.nodes) {return false, .Invalid_Value}
		node := pattern.nodes[current - 1]
		if node.kind == .Generic {return true, .None}
		if node.kind == .Unknown {return false, .Uncovered_Construct}
		if node.kind == .Concrete {return false, .None}
		if node.kind == .Map {
			key, key_error := retained_group_pattern_polymorphic(pattern, node.key)
			if key_error != .None || key {return key, key_error}
		}
		current = node.child
	}
	return false, .Uncovered_Construct
}

@(private="package", require_results)
retained_group_pattern_build :: proc(input: Retained_Check_Input, owner: Symbol_ID, pattern: ^Retained_Group_Pattern) -> Error {
	proven, proof_error := retained_prove_generic_procedure(input, owner)
	if proof_error != .None {return proof_error}
	if !proven {return .Uncovered_Construct}
	data := (^Retained_Checker_Data)(input.checker)
	entry, found, entry_error := retained_generic_declaration(data, owner)
	if entry_error != .None {return entry_error}
	if !found {return .Uncovered_Construct}
	for file in input.declaration_files {
		if file.file != entry.collected.file {continue}
		report: Uncovered_Report
		definition, definition_error := retained_declaration_input(input, entry, file, &report)
		if definition_error != .None {return definition_error}
		type_node := syntax.Node_ID(0)
		value, value_error := retained_declaration_value_node(definition, entry.collected, &type_node, &report)
		if value_error != .None {return value_error}
		expression, _, expression_error := retained_procedure_value(definition, value, &report)
		if expression_error != .None {return expression_error}
		signature, signature_error := syntax.first_child(definition.tree, expression)
		operator, operator_error := syntax.first_child(definition.tree, signature)
		parameters, parameters_error := syntax.next_sibling(definition.tree, operator)
		if signature_error != .None || operator_error != .None || parameters_error != .None || parameters == 0 {
			return .Invalid_Value
		}
		parameters_node, parameters_node_error := syntax.node(definition.tree, parameters)
		if parameters_node_error != .None {return .Invalid_Value}
		convention := ""
		if parameters_node.kind == .Calling_Convention {
			convention_error: Error
			convention, convention_error = retained_proc_written_convention(definition, parameters, &report)
			if convention_error != .None {return convention_error}
			parameters, parameters_error = syntax.next_sibling(definition.tree, parameters)
			if parameters_error != .None || parameters == 0 {return .Invalid_Value}
		}
		signature_scope, signature_scope_error := artifact_scope(data.artifact, definition.scope, .Block)
		if signature_scope_error != .None {return signature_scope_error}
		definition.scope, definition.signature_scope = signature_scope, signature_scope
		definition.context_availability = .Available if convention == "" else .Unavailable
		part, part_error := syntax.first_child(definition.tree, parameters)
		if part_error != .None {return .Invalid_Value}
		for part != 0 {
			info, info_error := retained_proc_part_type(definition, part, false, &report)
			if info_error != .None {return info_error}
			names, names_error := syntax.first_child(definition.tree, part)
			if names_error != .None || names == 0 {return .Invalid_Value}
			names_node, names_node_error := syntax.node(definition.tree, names)
			if names_node_error != .None {return .Invalid_Value}
			if names_node.kind == .Parameter_Prefix_List {
				names, names_error = syntax.next_sibling(definition.tree, names)
				if names_error != .None || names == 0 {return .Invalid_Value}
				names_node, names_node_error = syntax.node(definition.tree, names)
				if names_node_error != .None {return .Invalid_Value}
			}
			if names_node.kind != .Name_List {return .Uncovered_Construct}
			type_pattern := 0
			pattern_error := Error.None
			if info.type_node == 0 {
				default_input := definition
				default_input.diagnostics = nil
				value, default_error := retained_proc_inferred_default(default_input, info, &report)
				if default_error != .None {return default_error}
				type_pattern, pattern_error = retained_group_pattern_append(pattern, {.Concrete, 0, value.type, 0, 0})
			} else {
				type_node, type_node_error := syntax.node(definition.tree, info.type_node)
				if type_node_error != .None {return .Invalid_Value}
				if type_node.kind == .Typeid_Specialization {
					specialization, specialization_error := retained_generic_typeid_parts(definition.tree, info.type_node)
					if specialization_error != .None {return specialization_error}
					child, child_error := retained_group_pattern_type(definition, specialization, pattern, 0)
					if child_error != .None {return child_error}
					type_pattern, pattern_error = retained_group_pattern_append(pattern, {.Generic, child, 0, 0, 0})
				} else {
					type_pattern, pattern_error = retained_group_pattern_type(definition, info.type_node, pattern, 0)
				}
			}
			if pattern_error != .None {return pattern_error}
			if info.variadic {
				type_pattern, pattern_error = retained_group_pattern_append(pattern, {.Slice, type_pattern, 0, 0, 0})
				if pattern_error != .None {return pattern_error}
			}
			name, name_error := syntax.first_child(definition.tree, names)
			if name_error != .None || name == 0 {return .Invalid_Value}
			for name != 0 {
				name_node, name_node_error := syntax.node(definition.tree, name)
				if name_node_error != .None {return .Invalid_Value}
				if name_node.kind == .Polymorphic_Name {
					spelling, _, poly_error := retained_polymorphic_name(definition, name)
					if poly_error != .None {return poly_error}
					if len(pattern.bindings) == max(int) {return .Too_Large}
					if reserve(&pattern.bindings, len(pattern.bindings) + 1) != nil {return .Allocation_Failed}
					append(&pattern.bindings, Retained_Group_Pattern_Binding{spelling, type_pattern})
				} else if name_node.kind != .Name {return .Uncovered_Construct}
				if len(pattern.parameters) == max(int) {return .Too_Large}
				if reserve(&pattern.parameters, len(pattern.parameters) + 1) != nil {return .Allocation_Failed}
				append(&pattern.parameters, type_pattern)
				name, name_error = syntax.next_sibling(definition.tree, name)
				if name_error != .None {return .Invalid_Value}
			}
			part, part_error = syntax.next_sibling(definition.tree, part)
			if part_error != .None {return .Invalid_Value}
		}
		return .None
	}
	return .Uncovered_Construct
}

@(private="package", require_results)
retained_group_pattern_equal :: proc(artifact: Artifact, first: ^Retained_Group_Pattern, a: int, second: ^Retained_Group_Pattern, b: int, depth: int) -> (bool, bool, Error) {
	if depth >= 64 || a <= 0 || a > len(first.nodes) || b <= 0 || b > len(second.nodes) {
		return false, false, .Uncovered_Construct
	}
	left, right := first.nodes[a - 1], second.nodes[b - 1]
	if left.kind == .Unknown || right.kind == .Unknown {return false, false, .None}
	if left.kind == .Concrete && right.kind == .Concrete {
		equal, error := types_equal(artifact, left.type, right.type)
		return equal, error == .None, error
	}
	if left.kind != right.kind {
		if left.kind == .Concrete || right.kind == .Concrete {
			concrete, other := left, right
			if right.kind == .Concrete {concrete, other = right, left}
			type, type_error := type_identity(artifact, concrete.type)
			if type_error != .None {return false, false, type_error}
			info, info_error := type_info(artifact, type)
			if info_error != .None {return false, false, info_error}
			if info.kind == .Poly {return false, false, .Uncovered_Construct}
			if other.kind == .Pointer && info.kind == .Pointer ||
			   other.kind == .Multi_Pointer && info.kind == .Multi_Pointer ||
			   other.kind == .Slice && info.kind == .Slice ||
			   other.kind == .Dynamic_Array && info.kind == .Dynamic_Array ||
			   other.kind == .Array && info.kind == .Array ||
			   other.kind == .Fixed_Dynamic_Array && info.kind == .Fixed_Dynamic_Array ||
			   other.kind == .Map && info.kind == .Map ||
			   (other.kind == .SOA_Array || other.kind == .SOA_Slice || other.kind == .SOA_Dynamic) &&
			   info.kind == .Struct {return false, false, .None}
		}
		return false, true, .None
	}
	if left.kind == .Generic && (left.child == 0 || right.child == 0) {
		return left.child == right.child, true, .None
	}
	if (left.kind == .Array || left.kind == .Fixed_Dynamic_Array) && left.count != right.count {
		return false, true, .None
	}
	if left.kind == .Map {
		equal, known, error := retained_group_pattern_equal(artifact, first, left.key, second, right.key, depth + 1)
		if error != .None || !known || !equal {return equal, known, error}
	}
	return retained_group_pattern_equal(artifact, first, left.child, second, right.child, depth + 1)
}

@(private="package", require_results)
retained_generic_group_pattern_distinct :: proc(input: Retained_Check_Input, first, second: Symbol_ID) -> (bool, Error) {
	a := Retained_Group_Pattern{
		nodes = make([dynamic]Retained_Group_Pattern_Node, 0, 0, input.scratch),
		bindings = make([dynamic]Retained_Group_Pattern_Binding, 0, 0, input.scratch),
		parameters = make([dynamic]int, 0, 0, input.scratch),
	}
	b := Retained_Group_Pattern{
		nodes = make([dynamic]Retained_Group_Pattern_Node, 0, 0, input.scratch),
		bindings = make([dynamic]Retained_Group_Pattern_Binding, 0, 0, input.scratch),
		parameters = make([dynamic]int, 0, 0, input.scratch),
	}
	defer {
		delete(a.nodes); delete(a.bindings); delete(a.parameters)
		delete(b.nodes); delete(b.bindings); delete(b.parameters)
	}
	if error := retained_group_pattern_build(input, first, &a); error != .None {return false, error}
	if error := retained_group_pattern_build(input, second, &b); error != .None {return false, error}
	if len(a.parameters) != len(b.parameters) {return true, .None}
	artifact := (^Retained_Checker_Data)(input.checker).artifact
	unknown := false
	for parameter, index in a.parameters {
		equal, known, error := retained_group_pattern_equal(artifact, &a, parameter, &b, b.parameters[index], 0)
		if error != .None {return false, error}
		if !known {unknown = true; continue}
		if !equal {return true, .None}
	}
	if unknown {return false, .Uncovered_Construct}
	return false, .None
}
