package semantic

import "../diagnostic"
import "../source"
import "../syntax"

@(private="package")
Retained_Generic_Header_Name :: struct {
	name: string,
	span: source.Span,
	type_parameter: bool,
	symbolic_count: bool,
	polymorphic_type: bool,
}

@(private="package")
Retained_Generic_Header :: struct {
	names: [dynamic]Retained_Generic_Header_Name,
	duplicate, previous: source.Span,
	duplicate_name: string,
	duplicate_count: int,
	any_int_name: string,
	any_int_span: source.Span,
	any_int_count: int,
	polymorphic: bool,
	diagnostic_report: ^Uncovered_Report,
	diagnostic_recorded: bool,
}

@(private="package", require_results)
retained_generic_header_name :: proc(input: Retained_Check_Input, id: syntax.Node_ID, type_parameter: bool, header: ^Retained_Generic_Header, symbolic_count := false, polymorphic_type := false) -> Error {
	node, error := syntax.node(input.tree, id)
	view, view_error := source.view(input.snapshot)
	if error != .None || view_error != .None || node.kind != .Name ||
	   node.span.file != view.file || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
		return .Invalid_Value
	}
	name := view.text[int(node.span.start):int(node.span.end)]
	if name == "" {return .Invalid_Value}
	if name == "_" {return .None}
	for previous in header.names {
		if previous.name != name {continue}
		header.duplicate_count += 1
		if header.duplicate_count == 1 {
			header.duplicate = {node.span.file, node.span.start, node.span.start}
			header.previous = {previous.span.file, previous.span.start, previous.span.start}
			header.duplicate_name = name
		}
		return .None
	}
	if reserve(&header.names, len(header.names) + 1) != nil {return .Allocation_Failed}
	append(&header.names, Retained_Generic_Header_Name{name, node.span, type_parameter, symbolic_count, polymorphic_type})
	return .None
}

@(private="package", require_results)
retained_generic_prefix_type_element :: proc(tree: syntax.Tree, id: syntax.Node_ID, kind: syntax.Kind) -> (syntax.Node_ID, Error) {
	prefix, prefix_error := syntax.first_child(tree, id)
	if prefix_error != .None || prefix == 0 {return 0, .Invalid_Value}
	node, node_error := syntax.node(tree, prefix)
	if node_error != .None {return 0, .Invalid_Value}
	if kind == .Pointer_Type {
		if node.kind != .Operator || u64(node.tokens.end) != u64(node.tokens.start) + 1 {return 0, .Invalid_Value}
		token, token_error := syntax.token(tree, node.tokens.start)
		if token_error != .None || token.span != node.span || token.kind != .Pointer {return 0, .Invalid_Value}
	} else {
		if node.kind != .Type_Parameters {return 0, .Invalid_Value}
		marker, marker_error := syntax.first_child(tree, prefix)
		if marker_error != .None {return 0, .Invalid_Value}
		if kind == .Slice_Type {
			if marker != 0 {return 0, .Invalid_Value}
		} else {
			if marker == 0 {return 0, .Invalid_Value}
			marker_node, marker_node_error := syntax.node(tree, marker)
			after_marker, after_marker_error := syntax.next_sibling(tree, marker)
			if marker_node_error != .None || after_marker_error != .None || after_marker != 0 ||
			   marker_node.kind != .Operator || u64(marker_node.tokens.end) != u64(marker_node.tokens.start) + 1 {
				return 0, .Invalid_Value
			}
			token, token_error := syntax.token(tree, marker_node.tokens.start)
			valid := token.kind == .Pointer
			if kind == .Dynamic_Array_Type {valid = token.kind == .Kw_Dynamic}
			if token_error != .None || token.span != marker_node.span || !valid {
				return 0, .Invalid_Value
			}
		}
	}
	element, element_error := syntax.next_sibling(tree, prefix)
	if element_error != .None || element == 0 {return 0, .Invalid_Value}
	after, after_error := syntax.next_sibling(tree, element)
	if after_error != .None || after != 0 {return 0, .Invalid_Value}
	return element, .None
}

@(private="package", require_results)
retained_generic_header_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .None}
	node, error := syntax.node(input.tree, id)
	if error != .None {return false, .Invalid_Value}
	#partial switch node.kind {
	case .Polymorphic_Type:
		operator, operator_error := syntax.first_child(input.tree, id)
		if operator_error != .None || operator == 0 {return false, .Invalid_Value}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		name, name_error := syntax.next_sibling(input.tree, operator)
		if operator_node_error != .None || operator_node.kind != .Operator || name_error != .None || name == 0 ||
		   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return false, .Invalid_Value}
		token, token_error := syntax.token(input.tree, operator_node.tokens.start)
		after, after_error := syntax.next_sibling(input.tree, name)
		if token_error != .None || token.kind != .Dollar || token.span != operator_node.span ||
		   after_error != .None {return false, .Invalid_Value}
		if after != 0 {return false, .None}
		header.polymorphic = true
		if add_error := retained_generic_header_name(input, name, true, header, true, true); add_error != .None {return false, add_error}
		return true, .None
	case .Parenthesized_Expression, .Type_Region:
		child, child_error := syntax.first_child(input.tree, id)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, child)
		if after_error != .None || after != 0 {return false, .Invalid_Value}
		return retained_generic_header_type(input, child, header, depth + 1)
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Dynamic_Array_Type:
		element, element_error := retained_generic_prefix_type_element(input.tree, id, node.kind)
		if element_error != .None {return false, element_error}
		return retained_generic_header_type(input, element, header, depth + 1)
	case .Identifier_Expression:
		view, view_error := source.view(input.snapshot)
		if view_error != .None || node.span.file != view.file ||
		   node.span.end < node.span.start || node.span.end > u64(len(view.text)) {return false, .Invalid_Value}
		name := view.text[int(node.span.start):int(node.span.end)]
		for previous in header.names {
			if previous.name == name {return previous.type_parameter || previous.polymorphic_type, .None}
		}
		return retained_generic_header_concrete_type(input, id)
	case .Selector_Expression:
		independent, independent_error := retained_generic_default_independent(input, id, header)
		if independent_error != .None || !independent {return independent, independent_error}
		return retained_generic_header_concrete_type(input, id)
	case .Call_Expression:
		return retained_generic_header_record(input, id, header, depth)
	}
	return false, .None
}

@(private="package", require_results)
retained_generic_header_concrete_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, resolved: ^Type_ID = nil) -> (bool, Error) {
	if resolved != nil {resolved^ = 0}
	nested := input
	nested.node, nested.expected_type, nested.diagnostics = id, 0, nil
	local_report: Uncovered_Report
	type, type_error := retained_resolve_type(nested, &local_report)
	if type_error == .Uncovered_Construct || type_error == .Unresolved {return false, .None}
	if type_error != .None {return false, type_error}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	path: [65]Type_ID
	if !retained_type_proven(artifact, type, &path, 0) {return false, .None}
	_, known := retained_generic_self_cycle(nested, artifact, type, 0, &path, 0)
	if known && resolved != nil {resolved^ = type}
	return known, .None
}

@(private="package", require_results)
retained_generic_typeid_specialization :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header) -> (bool, Error) {
	specialization, parts_error := retained_generic_typeid_parts(input.tree, id)
	if parts_error != .None {return false, parts_error}
	return retained_generic_declaration_type(input, specialization, header, 0)
}

@(private="package", require_results)
retained_generic_typeid_parts :: proc(tree: syntax.Tree, id: syntax.Node_ID) -> (syntax.Node_ID, Error) {
	base, base_error := syntax.first_child(tree, id)
	operator, operator_error := syntax.next_sibling(tree, base)
	specialization, specialization_error := syntax.next_sibling(tree, operator)
	if base_error != .None || operator_error != .None || specialization_error != .None ||
	   base == 0 || operator == 0 || specialization == 0 {return 0, .Invalid_Value}
	base_node, base_node_error := syntax.node(tree, base)
	operator_node, operator_node_error := syntax.node(tree, operator)
	after, after_error := syntax.next_sibling(tree, specialization)
	if base_node_error != .None || base_node.kind != .Identifier_Expression ||
	   base_node.tokens.end != base_node.tokens.start + 1 ||
	   operator_node_error != .None || operator_node.kind != .Operator ||
	   operator_node.tokens.end != operator_node.tokens.start + 1 || after_error != .None || after != 0 {
		return 0, .Invalid_Value
	}
	base_token, base_token_error := syntax.token(tree, base_node.tokens.start)
	operator_token, operator_token_error := syntax.token(tree, operator_node.tokens.start)
	if base_token_error != .None || base_token.kind != .Kw_Typeid || base_token.span != base_node.span ||
	   operator_token_error != .None || operator_token.kind != .Divide || operator_token.span != operator_node.span {
		return 0, .Invalid_Value
	}
	return specialization, .None
}

@(private="package", require_results)
retained_generic_declaration_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header, depth: int) -> (bool, Error) {
	if depth >= 64 {return false, .None}
	node, error := syntax.node(input.tree, id)
	if error != .None {return false, .Invalid_Value}
	#partial switch node.kind {
	case .Parenthesized_Expression, .Type_Region:
		child, child_error := syntax.first_child(input.tree, id)
		if child_error != .None || child == 0 {return false, .Invalid_Value}
		after, after_error := syntax.next_sibling(input.tree, child)
		if after_error != .None || after != 0 {return false, .Invalid_Value}
		return retained_generic_declaration_type(input, child, header, depth + 1)
	case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Dynamic_Array_Type:
		element, element_error := retained_generic_prefix_type_element(input.tree, id, node.kind)
		if element_error != .None {return false, element_error}
		return retained_generic_declaration_type(input, element, header, depth + 1)
	case .Procedure_Type:
		return retained_generic_nested_procedure(input, id, header, depth + 1)
	case .Polymorphic_Type:
		name, _, name_error := retained_generic_syntax_name(input, id, true)
		if name_error == .Uncovered_Construct {return false, .None}
		if name_error != .None {return false, name_error}
		marker, marker_error := syntax.first_child(input.tree, id)
		name_node, name_node_error := syntax.next_sibling(input.tree, marker)
		slash, slash_error := syntax.next_sibling(input.tree, name_node)
		if marker_error != .None || name_node_error != .None || slash_error != .None {return false, .Invalid_Value}
		if name == "" {return false, .None}
		if slash != 0 {
			operator, operator_error := syntax.node(input.tree, slash)
			specialization, specialization_error := syntax.next_sibling(input.tree, slash)
			if operator_error != .None || operator.kind != .Operator || operator.tokens.end != operator.tokens.start + 1 ||
			   specialization_error != .None || specialization == 0 {return false, .Invalid_Value}
			token, token_error := syntax.token(input.tree, operator.tokens.start)
			after, after_error := syntax.next_sibling(input.tree, specialization)
			if token_error != .None || token.kind != .Divide || token.span != operator.span || after_error != .None || after != 0 {
				return false, .Invalid_Value
			}
			known, known_error := retained_generic_declaration_type(input, specialization, header, depth + 1)
			if known_error != .None || !known {return known, known_error}
		}
		header.polymorphic = true
		if add_error := retained_generic_header_name(input, name_node, true, header, slash == 0, true); add_error != .None {return false, add_error}
		return true, .None
	case .Type_Directive:
		hash, hash_error := syntax.first_child(input.tree, id)
		name, name_error := syntax.next_sibling(input.tree, hash)
		value, value_error := syntax.next_sibling(input.tree, name)
		if hash_error != .None || name_error != .None || value_error != .None || hash == 0 || name == 0 || value == 0 {
			return false, .Invalid_Value
		}
		hash_node, hash_node_error := syntax.node(input.tree, hash)
		name_node, name_node_error := syntax.node(input.tree, name)
		after, after_error := syntax.next_sibling(input.tree, value)
		view, view_error := source.view(input.snapshot)
		if hash_node_error != .None || hash_node.kind != .Operator || hash_node.tokens.end != hash_node.tokens.start + 1 ||
		   name_node_error != .None || name_node.kind != .Name || after_error != .None || after != 0 ||
		   view_error != .None || source.validate_span(input.snapshot, name_node.span) != .None {
			return false, .Invalid_Value
		}
		token, token_error := syntax.token(input.tree, hash_node.tokens.start)
		if token_error != .None || token.kind != .Hash || token.span != hash_node.span {return false, .Invalid_Value}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if spelling != "soa" && spelling != "simd" {return false, .None}
		shape, shape_node, shape_error := retained_builtin_unparen(input.tree, value)
		if shape_error != .None {return false, shape_error}
		if spelling == "simd" {
			if shape_node.kind != .Array_Type {return false, .None}
			count_node, element, parts_error := retained_generic_array_parts(input.tree, shape, .Array_Type)
			if parts_error != .None {return false, parts_error}
			count: u64
			symbolic := false
			known, count_error := retained_generic_declaration_count(input, count_node, header, &count, &symbolic)
			if count_error != .None || !known {return known, count_error}
			if !symbolic && (count == 0 || count > 64 || count & (count - 1) != 0) {return false, .None}
			polymorphic, polymorphic_error := retained_generic_type_polymorphic(input, element, header)
			if polymorphic_error != .None {return false, polymorphic_error}
			if polymorphic {return retained_generic_declaration_type(input, element, header, depth + 1)}
			type := Type_ID(0)
			element_known, type_error := retained_generic_header_concrete_type(input, element, &type)
			if type_error != .None || !element_known {return element_known, type_error}
			data := (^Retained_Checker_Data)(input.checker)
			return retained_simd_element_valid(data.artifact, type)
		}
		if shape_node.kind != .Array_Type && shape_node.kind != .Slice_Type && shape_node.kind != .Dynamic_Array_Type {
			return false, .None
		}
		known, known_error := retained_generic_declaration_type(input, value, header, depth + 1)
		if known_error != .None || !known {return known, known_error}
		parameters, parameters_error := syntax.first_child(input.tree, shape)
		element, element_error := syntax.next_sibling(input.tree, parameters)
		if parameters_error != .None || element_error != .None || parameters == 0 || element == 0 {
			return false, .Invalid_Value
		}
		polymorphic, polymorphic_error := retained_generic_type_polymorphic(input, element, header)
		if polymorphic_error != .None {return false, polymorphic_error}
		if polymorphic {
			if shape_node.kind == .Dynamic_Array_Type {
				allocator, allocator_error := retained_runtime_type(input, .Allocator)
				if allocator_error == .Unresolved || allocator_error == .Invalid_Kind {return false, .None}
				if allocator_error != .None {return false, allocator_error}
				artifact, artifact_error := artifact_data((^Retained_Checker_Data)(input.checker).artifact)
				if artifact_error != .None {return false, artifact_error}
				path: [65]Type_ID
				if !retained_type_proven(artifact, allocator, &path, 0) {return false, .None}
			}
			return true, .None
		}
		independent, independent_error := retained_generic_default_independent(input, id, header)
		if independent_error != .None || !independent {return independent, independent_error}
		nested := input
		nested.node, nested.expected_type, nested.diagnostics = id, 0, nil
		report: Uncovered_Report
		type, type_error := retained_resolve_type(nested, &report)
		if type_error == .Uncovered_Construct || type_error == .Unresolved {return false, .None}
		if type_error != .None {return false, type_error}
		artifact, artifact_error := artifact_data((^Retained_Checker_Data)(input.checker).artifact)
		if artifact_error != .None {return false, artifact_error}
		path: [65]Type_ID
		return retained_type_proven(artifact, type, &path, 0), .None
	case .Array_Type, .Fixed_Dynamic_Array_Type:
		count, element, parts_error := retained_generic_array_parts(input.tree, id, node.kind)
		if parts_error != .None {return false, parts_error}
		known, known_error := retained_generic_declaration_count(input, count, header)
		if known_error != .None || !known {return known, known_error}
		return retained_generic_declaration_type(input, element, header, depth + 1)
	case .Bit_Set_Type:
		operator, operator_error := syntax.first_child(input.tree, id)
		parameters, parameters_error := syntax.next_sibling(input.tree, operator)
		if operator_error != .None || parameters_error != .None || operator == 0 || parameters == 0 {
			return false, .Invalid_Value
		}
		operator_node, operator_node_error := syntax.node(input.tree, operator)
		parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
		after, after_error := syntax.next_sibling(input.tree, parameters)
		if operator_node_error != .None || operator_node.kind != .Operator ||
		   operator_node.tokens.end != operator_node.tokens.start + 1 ||
		   parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
		   after_error != .None || after != 0 {return false, .Invalid_Value}
		token, token_error := syntax.token(input.tree, operator_node.tokens.start)
		if token_error != .None || token.kind != .Kw_Bit_Set || token.span != operator_node.span {
			return false, .Invalid_Value
		}
		element, element_error := syntax.first_child(input.tree, parameters)
		if element_error != .None || element == 0 {return false, .Invalid_Value}
		separator, separator_error := syntax.next_sibling(input.tree, element)
		if separator_error != .None {return false, .Invalid_Value}
		if separator != 0 {
			separator_node, separator_node_error := syntax.node(input.tree, separator)
			backing, backing_error := syntax.next_sibling(input.tree, separator)
			if separator_node_error != .None || separator_node.kind != .Operator ||
			   separator_node.tokens.end != separator_node.tokens.start + 1 ||
			   backing_error != .None || backing == 0 {return false, .Invalid_Value}
			separator_token, separator_token_error := syntax.token(input.tree, separator_node.tokens.start)
			after_backing, after_backing_error := syntax.next_sibling(input.tree, backing)
			if separator_token_error != .None || separator_token.kind != .Semicolon ||
			   separator_token.span != separator_node.span || after_backing_error != .None || after_backing != 0 {
				return false, .Invalid_Value
			}
		}
		known, known_error := retained_generic_declaration_type(input, element, header, depth + 1)
		if known_error != .None || !known {return known, known_error}
		generic, generic_error := retained_generic_is_generic_type(input, element, header)
		if generic_error != .None || generic {return generic, generic_error}
		independent, independent_error := retained_generic_default_independent(input, id, header)
		if independent_error != .None || !independent {return independent, independent_error}
		return retained_generic_header_concrete_type(input, id)
	case .Map_Type:
		if input.options.bedrock {return false, .None}
		key, value, parts_error := retained_generic_map_parts(input.tree, id)
		if parts_error != .None {return false, parts_error}
		known, known_error := retained_generic_declaration_type(input, key, header, depth + 1)
		if known_error != .None || !known {return known, known_error}
		polymorphic, polymorphic_error := retained_generic_type_polymorphic(input, key, header)
		if polymorphic_error != .None || !polymorphic {return polymorphic, polymorphic_error}
		_, key_node, key_error := retained_builtin_unparen(input.tree, key)
		if key_error != .None {return false, key_error}
		valid_key, valid_error := retained_generic_is_generic_type(input, key, header)
		if valid_error != .None {return false, valid_error}
		valid_key = valid_key || key_node.kind == .Pointer_Type || key_node.kind == .Multi_Pointer_Type
		if !valid_key {return false, .None}
		known, known_error = retained_generic_declaration_type(input, value, header, depth + 1)
		if known_error != .None || !known {return known, known_error}
		data := (^Retained_Checker_Data)(input.checker)
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return false, artifact_error}
		runtime_symbols: [4]Symbol_ID
		for identity, index in ([?]Retained_Runtime_Entity{.Allocator, .Map_Info, .Map_Cell_Info, .Raw_Map}) {
			runtime_type, runtime_error := retained_runtime_type(input, identity)
			if runtime_error == .Unresolved || runtime_error == .Invalid_Kind {return false, .None}
			if runtime_error != .None {return false, runtime_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, runtime_type, &path, 0) {return false, .None}
			symbol, symbol_error := retained_runtime_entity(input, identity)
			if symbol_error != .None {return false, symbol_error}
			runtime_symbols[index] = symbol
		}
		if input.retention_owner != 0 {
			for symbol in runtime_symbols {
				if dependency_error := artifact_record_retention_dependency(data.artifact, {
					owner = input.retention_owner, symbol = symbol, reason = .Runtime_Support, span = node.span,
				}); dependency_error != .None {return false, dependency_error}
			}
		}
		return true, .None
	}
	return retained_generic_header_type(input, id, header, depth)
}

@(private="package", require_results)
retained_generic_is_generic_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header) -> (bool, Error) {
	inner, node, node_error := retained_builtin_unparen(input.tree, id)
	if node_error != .None {return false, node_error}
	if node.kind == .Polymorphic_Type {return true, .None}
	if node.kind != .Identifier_Expression {return false, .None}
	name, name_error := retained_generic_syntax_identifier(input, inner)
	if name_error != .None {return false, name_error}
	for previous in header.names {
		if previous.name == name {return previous.polymorphic_type, .None}
	}
	return false, .None
}

@(private="package", require_results)
retained_generic_array_parts :: proc(tree: syntax.Tree, id: syntax.Node_ID, kind: syntax.Kind) -> (syntax.Node_ID, syntax.Node_ID, Error) {
	parameters, parameters_error := syntax.first_child(tree, id)
	if parameters_error != .None || parameters == 0 {return 0, 0, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(tree, parameters)
	element, element_error := syntax.next_sibling(tree, parameters)
	if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
	   element_error != .None || element == 0 {return 0, 0, .Invalid_Value}
	after_element, after_error := syntax.next_sibling(tree, element)
	if after_error != .None || after_element != 0 {return 0, 0, .Invalid_Value}
	count, count_error := syntax.first_child(tree, parameters)
	if count_error != .None || count == 0 {return 0, 0, .Invalid_Value}
	if kind == .Fixed_Dynamic_Array_Type {
		marker, marker_error := syntax.node(tree, count)
		separator, separator_error := syntax.next_sibling(tree, count)
		if marker_error != .None || marker.kind != .Operator || marker.tokens.end != marker.tokens.start + 1 ||
		   separator_error != .None || separator == 0 {return 0, 0, .Invalid_Value}
		marker_token, marker_token_error := syntax.token(tree, marker.tokens.start)
		separator_node, separator_node_error := syntax.node(tree, separator)
		if marker_token_error != .None || marker_token.kind != .Kw_Dynamic || marker_token.span != marker.span ||
		   separator_node_error != .None || separator_node.kind != .Operator ||
		   separator_node.tokens.end != separator_node.tokens.start + 1 {return 0, 0, .Invalid_Value}
		separator_token, separator_token_error := syntax.token(tree, separator_node.tokens.start)
		if separator_token_error != .None || separator_token.kind != .Semicolon || separator_token.span != separator_node.span {
			return 0, 0, .Invalid_Value
		}
		count, count_error = syntax.next_sibling(tree, separator)
		if count_error != .None || count == 0 {return 0, 0, .Invalid_Value}
	}
	after_count, after_count_error := syntax.next_sibling(tree, count)
	if after_count_error != .None || after_count != 0 {return 0, 0, .Invalid_Value}
	return count, element, .None
}

@(private="package", require_results)
retained_generic_declaration_count :: proc(
	input: Retained_Check_Input, id: syntax.Node_ID, header: ^Retained_Generic_Header,
	resolved: ^u64 = nil, symbolic: ^bool = nil,
) -> (bool, Error) {
	if resolved != nil {resolved^ = 0}
	if symbolic != nil {symbolic^ = false}
	inner, node, node_error := retained_builtin_unparen(input.tree, id)
	if node_error != .None {return false, node_error}
	if node.kind == .Polymorphic_Type {
		_, _, name_error := retained_generic_syntax_name(input, inner)
		if name_error == .Uncovered_Construct {return false, .None}
		if name_error != .None {return false, name_error}
		marker, marker_error := syntax.first_child(input.tree, inner)
		name, name_node_error := syntax.next_sibling(input.tree, marker)
		if marker_error != .None || name_node_error != .None || name == 0 {return false, .Invalid_Value}
		header.polymorphic = true
		if add_error := retained_generic_header_name(input, name, true, header, true, true); add_error != .None {return false, add_error}
		if symbolic != nil {symbolic^ = true}
		return true, .None
	}
	if node.kind == .Identifier_Expression {
		name, name_error := retained_generic_syntax_identifier(input, inner)
		if name_error != .None {return false, name_error}
		for previous in header.names {
			if previous.name == name {
				if symbolic != nil {symbolic^ = previous.symbolic_count}
				return previous.symbolic_count, .None
			}
		}
	}
	independent, independent_error := retained_generic_default_independent(input, inner, header)
	if independent_error != .None || !independent {return independent, independent_error}
	nested := input
	nested.node, nested.expected_type, nested.diagnostics = inner, 0, nil
	report: Uncovered_Report
	operand, operand_error := check_retained_expression(nested, &report)
	if operand_error == .Uncovered_Construct || operand_error == .Unresolved {return false, .None}
	if operand_error != .None {return false, operand_error}
	count, known, count_error := retained_array_count(nested, operand)
	if count_error != .None {return false, count_error}
	if known && resolved != nil {resolved^ = count}
	return known && retained_array_count_proven(count), .None
}

@(private="package", require_results)
retained_generic_type_polymorphic :: proc(
	input: Retained_Check_Input, root: syntax.Node_ID, header: ^Retained_Generic_Header,
	include_type_parameters := false,
) -> (bool, Error) {
	current := root
	for {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Polymorphic_Type {return true, .None}
		if node.kind == .Identifier_Expression {
			name, name_error := retained_generic_syntax_identifier(input, current)
			if name_error != .None {return false, name_error}
			for previous in header.names {
				if previous.name == name && (previous.polymorphic_type ||
				   include_type_parameters && previous.type_parameter) {return true, .None}
			}
		}
		child, child_error := syntax.first_child(input.tree, current)
		if child_error != .None {return false, .Invalid_Value}
		if child != 0 {current = child; continue}
		for current != root {
			next, next_error := syntax.next_sibling(input.tree, current)
			if next_error != .None {return false, .Invalid_Value}
			if next != 0 {current = next; break}
			parent, parent_error := syntax.node(input.tree, current)
			if parent_error != .None || parent.parent == 0 {return false, .Invalid_Value}
			current = parent.parent
		}
		if current == root {return false, .None}
	}
}

@(private="package", require_results)
retained_generic_default_independent :: proc(input: Retained_Check_Input, root: syntax.Node_ID, header: ^Retained_Generic_Header) -> (bool, Error) {
	current := root
	for {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Identifier_Expression {
			name, name_error := retained_generic_syntax_identifier(input, current)
			if name_error != .None {return false, name_error}
			for previous in header.names {
				if previous.name == name {return false, .None}
			}
		}
		child, child_error := syntax.first_child(input.tree, current)
		if child_error != .None {return false, .Invalid_Value}
		if child != 0 {current = child; continue}
		for current != root {
			next, next_error := syntax.next_sibling(input.tree, current)
			if next_error != .None {return false, .Invalid_Value}
			if next != 0 {current = next; break}
			parent, parent_error := syntax.node(input.tree, current)
			if parent_error != .None || parent.parent == 0 {return false, .Invalid_Value}
			current = parent.parent
		}
		if current == root {return true, .None}
	}
}

@(private="package", require_results)
retained_generic_no_alias_type :: proc(input: Retained_Check_Input, id: syntax.Node_ID, resolved: Type_ID) -> (bool, Error) {
	_, node, node_error := retained_builtin_unparen(input.tree, id)
	if node_error != .None {return false, node_error}
	if node.kind == .Pointer_Type || node.kind == .Multi_Pointer_Type {return true, .None}
	if resolved == 0 {return false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	base, base_error := retained_underlying_type(data.artifact, resolved)
	if base_error != .None {return false, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return false, info_error}
	basic := retained_legacy_basic(info)
	return info.kind == .Pointer || info.kind == .Multi_Pointer || info.kind == .Proc ||
	       basic == .Rawptr || basic == .CString || basic == .CString16, .None
}

@(private="package", require_results)
retained_prove_generic_procedure :: proc(input: Retained_Check_Input, owner: Symbol_ID, variadic: ^bool = nil) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	entry, found, entry_error := retained_generic_declaration(data, owner)
	if entry_error != .None {return false, entry_error}
	if !found || entry.variable || entry.collected.value_index != 0 || entry.declaring_scope != entry.file_scope {
		return false, .None
	}
	file_index := -1
	for file, index in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return false, .Invalid_Value}
		file_index = index
	}
	if file_index < 0 {return false, .None}
	report: Uncovered_Report
	definition, context_error := retained_declaration_input(input, entry, input.declaration_files[file_index], &report)
	if context_error != .None {return false, context_error}
	declaration, declaration_error := syntax.node(definition.tree, entry.collected.declaration)
	if declaration_error != .None {return false, .Invalid_Value}
	if declaration.kind != .Value_Declaration {return false, .None}
	require_results := false
	if declaration.parent != 1 {
		attribute_error: Error
		attributes := definition
		attributes.diagnostics = nil
		features: Retained_Procedure_Features
		no_sanitize := u8(0)
		require_results, attribute_error = retained_procedure_attributes(attributes, entry.collected.declaration, entry.conditional_selected, &report, features = &features, no_sanitize = &no_sanitize)
		if attribute_error == .Uncovered_Construct {return false, .None}
		if attribute_error != .None {return false, attribute_error}
	}
	type_node := syntax.Node_ID(0)
	expression, value_error := retained_declaration_value_node(definition, entry.collected, &type_node, &report)
	if value_error == .Uncovered_Construct {return false, .None}
	if value_error != .None {return false, value_error}
	if type_node != 0 {return false, .None}
	expression, _, value_error = retained_procedure_value(definition, expression, &report)
	if value_error == .Uncovered_Construct {return false, .None}
	if value_error != .None {return false, value_error}
	signature, signature_error := syntax.first_child(definition.tree, expression)
	body, body_error := syntax.next_sibling(definition.tree, signature)
	if signature_error != .None || signature == 0 || body_error != .None || body == 0 {return false, .Invalid_Value}
	signature_node, signature_node_error := syntax.node(definition.tree, signature)
	body_node, body_node_error := syntax.node(definition.tree, body)
	after_body, after_body_error := syntax.next_sibling(definition.tree, body)
	if signature_node_error != .None || body_node_error != .None || after_body_error != .None {return false, .Invalid_Value}
	if signature_node.kind != .Procedure_Type || after_body != 0 {return false, .None}
	if body_node.kind == .Region {
		body, body_error = syntax.first_child(definition.tree, body)
		if body_error != .None || body == 0 {return false, .Invalid_Value}
		after, after_error := syntax.next_sibling(definition.tree, body)
		body_node, body_node_error = syntax.node(definition.tree, body)
		if after_error != .None || body_node_error != .None {return false, .Invalid_Value}
		if after != 0 {return false, .None}
	}
	if body_node.kind != .Block_Statement {return false, .None}
	operator, operator_error := syntax.first_child(definition.tree, signature)
	parameters, parameters_error := syntax.next_sibling(definition.tree, operator)
	if operator_error != .None || operator == 0 || parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(definition.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   operator_node.tokens.end != operator_node.tokens.start + 1 {return false, .Invalid_Value}
	operator_token, operator_token_error := syntax.token(definition.tree, operator_node.tokens.start)
	if operator_token_error != .None || operator_token.kind != .Kw_Proc || operator_token.span != operator_node.span {
		return false, .Invalid_Value
	}
	parameters_node, parameters_node_error := syntax.node(definition.tree, parameters)
	if parameters_node_error != .None {return false, .Invalid_Value}
	convention := ""
	if parameters_node.kind == .Calling_Convention {
		convention_error: Error
		convention, convention_error = retained_proc_written_convention(definition, parameters, &report)
		if convention_error == .Uncovered_Construct || convention_error == .Invalid_Kind {return false, .None}
		if convention_error != .None {return false, convention_error}
		parameters, parameters_error = syntax.next_sibling(definition.tree, parameters)
		if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
		parameters_node, parameters_node_error = syntax.node(definition.tree, parameters)
		if parameters_node_error != .None {return false, .Invalid_Value}
	}
	if parameters_node.kind != .Parameter_List {return false, .None}
	signature_scope, signature_scope_error := artifact_scope(data.artifact, definition.scope, .Block)
	if signature_scope_error != .None {return false, signature_scope_error}
	definition.scope, definition.signature_scope = signature_scope, signature_scope
	definition.context_availability = .Available if convention == "" else .Unavailable
	header := Retained_Generic_Header{}
	defer delete(header.names)
	saw_variadic := false
	part, part_error := syntax.first_child(definition.tree, parameters)
	if part_error != .None {return false, .Invalid_Value}
	for part != 0 {
		part_node, part_node_error := syntax.node(definition.tree, part)
		if part_node_error != .None {return false, .Invalid_Value}
		if part_node.kind != .Parameter_Declaration {return false, .None}
		info, info_error := retained_proc_part_type(definition, part, false, &report)
		if info_error == .Uncovered_Construct {return false, .None}
		if info_error != .None {return false, info_error}
		if info.c_vararg || info.invalid_c_vararg || info.using_param {return false, .None}
		if info.variadic {
			if saw_variadic || info.default_node != 0 {return false, .None}
			saw_variadic = true
		} else if saw_variadic && info.default_node == 0 {return false, .None}
		names, names_error := syntax.first_child(definition.tree, part)
		if names_error != .None || names == 0 {return false, .Invalid_Value}
		names_node, names_node_error := syntax.node(definition.tree, names)
		if names_node_error != .None {return false, .Invalid_Value}
		if names_node.kind == .Parameter_Prefix_List {
			names, names_error = syntax.next_sibling(definition.tree, names)
			if names_error != .None || names == 0 {return false, .Invalid_Value}
			names_node, names_node_error = syntax.node(definition.tree, names)
			if names_node_error != .None {return false, .Invalid_Value}
		}
		if names_node.kind != .Name_List {return false, .None}
		specialized_typeid := false
		if info.type_node != 0 {
			type_node, type_node_error := syntax.node(definition.tree, info.type_node)
			if type_node_error != .None {return false, .Invalid_Value}
			specialized_typeid = type_node.kind == .Typeid_Specialization
			known := false
			known_error := Error.None
			if specialized_typeid {
				known, known_error = retained_generic_typeid_specialization(definition, info.type_node, &header)
			} else {
				known, known_error = retained_generic_declaration_type(definition, info.type_node, &header, 0)
			}
			if known_error != .None {return false, known_error}
			if !known {return false, .None}
		} else if info.default_node == 0 {return false, .None}
		parameter_typeid := specialized_typeid
		constant_type := true
		nested := definition
		nested.node, nested.diagnostics = info.type_node, nil
		local_report: Uncovered_Report
		type := Type_ID(0)
		type_error := Error.Uncovered_Construct
		if info.type_node != 0 && !specialized_typeid {
			independent, independent_error := retained_generic_default_independent(definition, info.type_node, &header)
			if independent_error != .None {return false, independent_error}
			if independent {type, type_error = retained_resolve_type(nested, &local_report)}
		}
		if type_error != .None && type_error != .Uncovered_Construct && type_error != .Unresolved {return false, type_error}
		if info.default_node != 0 {
			if type_error == .None {
				if obligation_error := retained_program_typeid_default(definition, type, info.type_node); obligation_error != .None {
					return false, obligation_error
				}
			}
			independent, independent_error := retained_generic_default_independent(definition, info.default_node, &header)
			if independent_error != .None {return false, independent_error}
			if !independent {return false, .None}
			default_input := definition
			default_input.diagnostics = nil
			if info.type_node == 0 {
				value, default_error := retained_proc_inferred_default(default_input, info, &local_report)
				if default_error == .Uncovered_Construct || default_error == .Unresolved {return false, .None}
				if default_error != .None {return false, default_error}
				type, type_error = value.type, .None
			} else {
				if type_error != .None {return false, .None}
				default_input.node, default_input.expected_type = info.default_node, type
				_, _, default_error := retained_checked_parameter_default(default_input, type, &local_report)
				if default_error == .Uncovered_Construct || default_error == .Unresolved {return false, .None}
				if default_error != .None {return false, default_error}
			}
		}
		if type_error == .None {
			base, base_error := retained_underlying_type(data.artifact, type)
			if base_error != .None {return false, base_error}
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return false, artifact_error}
			type_info := artifact.types[int(base) - 1]
			parameter_typeid = retained_legacy_basic(type_info) == .Typeid
			constant_error: Error
			constant_type, constant_error = retained_generic_constant_type(data.artifact, type)
			if constant_error != .None {return false, constant_error}
		}
		if info.any_int {
			if type_error != .None {return false, .None}
			valid, valid_error := is_any_int_parameter_type(data.artifact, type)
			if valid_error != .None {return false, valid_error}
			if !valid {return false, .None}
		}
		if info.no_alias {
			if info.type_node == 0 {return false, .None}
			valid, valid_error := retained_generic_no_alias_type(definition, info.type_node, type)
			if valid_error != .None {return false, valid_error}
			if !valid {return false, .None}
		}
		name, name_error := syntax.first_child(definition.tree, names)
		if name_error != .None || name == 0 {return false, .Invalid_Value}
		name_count := 0
		for name != 0 {
			name_node, name_node_error := syntax.node(definition.tree, name)
			if name_node_error != .None {return false, .Invalid_Value}
			actual := name
			polymorphic := name_node.kind == .Polymorphic_Name
			if polymorphic {
				if type_error != .None && !specialized_typeid || !constant_type ||
				   info.any_int || info.no_alias || info.no_broadcast && parameter_typeid ||
				   info.default_node != 0 {return false, .None}
				marker, marker_error := syntax.first_child(definition.tree, name)
				actual, name_error = syntax.next_sibling(definition.tree, marker)
				if marker_error != .None || name_error != .None || actual == 0 {return false, .Invalid_Value}
				if _, _, poly_error := retained_polymorphic_name(definition, name); poly_error != .None {return false, poly_error}
				header.polymorphic = true
			} else if name_node.kind != .Name || specialized_typeid {return false, .None}
			symbolic_count := polymorphic && !parameter_typeid && type_error == .None
			if add_error := retained_generic_header_name(definition, actual, polymorphic && parameter_typeid, &header, symbolic_count, specialized_typeid); add_error != .None {
				return false, add_error
			}
			name_count += 1
			name, name_error = syntax.next_sibling(definition.tree, name)
			if name_error != .None {return false, .Invalid_Value}
		}
		if (info.default_node != 0 || info.variadic) && name_count != 1 {return false, .None}
		part, part_error = syntax.next_sibling(definition.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	if !header.polymorphic || header.duplicate_count != 0 {return false, .None}
	next, next_error := syntax.next_sibling(definition.tree, parameters)
	if next_error != .None {return false, .Invalid_Value}
	results := 0
	second_result := syntax.Node_ID(0)
	second_polymorphic := false
	if next != 0 {
		node, node_error := syntax.node(definition.tree, next)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Operator {
			if node.tokens.end != node.tokens.start + 1 {return false, .Invalid_Value}
			token, token_error := syntax.token(definition.tree, node.tokens.start)
			if token_error != .None || token.kind != .Arrow || token.span != node.span {return false, .Invalid_Value}
			list, list_error := syntax.next_sibling(definition.tree, next)
			if list_error != .None || list == 0 {return false, .Invalid_Value}
			list_node, list_node_error := syntax.node(definition.tree, list)
			if list_node_error != .None {return false, .Invalid_Value}
			if list_node.kind != .Result_List {return false, .None}
			part, part_error = syntax.first_child(definition.tree, list)
			if part_error != .None {return false, .Invalid_Value}
			for part != 0 {
				part_node, part_node_error := syntax.node(definition.tree, part)
				if part_node_error != .None {return false, .Invalid_Value}
				result_type := part
				names := syntax.Node_ID(0)
				if part_node.kind == .Parameter_Declaration {
					info, info_error := retained_proc_part_type(definition, part, true, &report)
					if info_error == .Uncovered_Construct {return false, .None}
					if info_error != .None {return false, info_error}
					if info.type_node == 0 || info.default_node != 0 || info.variadic ||
					   info.c_vararg || info.invalid_c_vararg || info.any_int || info.no_alias ||
					   info.no_broadcast || info.using_param {
						return false, .None
					}
					result_type = info.type_node
					names, part_error = syntax.first_child(definition.tree, part)
					if part_error != .None || names == 0 {return false, .Invalid_Value}
					names_node, names_error := syntax.node(definition.tree, names)
					if names_error != .None {return false, .Invalid_Value}
					if names_node.kind != .Name_List {names = 0}
				}
				before := len(header.names)
				polymorphic, polymorphic_error := retained_generic_result_dependency(definition, result_type, &header)
				if polymorphic_error == .Uncovered_Construct {return false, .None}
				if polymorphic_error != .None {return false, polymorphic_error}
				if !polymorphic {
					known, known_error := retained_generic_declaration_type(definition, result_type, &header, 0)
					if known_error != .None {return false, known_error}
					if !known || len(header.names) != before || header.duplicate_count != 0 {return false, .None}
					polymorphic, polymorphic_error = retained_generic_type_polymorphic(definition, result_type, &header)
					if polymorphic_error != .None {return false, polymorphic_error}
				}
				if names == 0 {
					if results == 1 {second_result, second_polymorphic = result_type, polymorphic}
					results += 1
				} else {
					view, view_error := source.view(definition.snapshot)
					if view_error != .None {return false, .Invalid_Value}
					name, name_error := syntax.first_child(definition.tree, names)
					if name_error != .None || name == 0 {return false, .Invalid_Value}
					for name != 0 {
						name_node, name_node_error := syntax.node(definition.tree, name)
						if name_node_error != .None || name_node.kind != .Name ||
						   source.validate_span(definition.snapshot, name_node.span) != .None {return false, .Invalid_Value}
						if view.text[int(name_node.span.start):int(name_node.span.end)] == "_" {return false, .None}
						if add_error := retained_generic_header_name(definition, name, false, &header); add_error != .None {
							return false, add_error
						}
						if header.duplicate_count != 0 {return false, .None}
						if results == 1 {second_result, second_polymorphic = result_type, polymorphic}
						results += 1
						name, name_error = syntax.next_sibling(definition.tree, name)
						if name_error != .None {return false, .Invalid_Value}
					}
				}
				part, part_error = syntax.next_sibling(definition.tree, part)
				if part_error != .None {return false, .Invalid_Value}
			}
			next, next_error = syntax.next_sibling(definition.tree, list)
			if next_error != .None {return false, .Invalid_Value}
		}
	}
	if require_results && results == 0 {return false, .None}
	if next != 0 {
		node, node_error := syntax.node(definition.tree, next)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Where_Clause {
			next, next_error = syntax.next_sibling(definition.tree, next)
			if next_error != .None {return false, .Invalid_Value}
		}
		if next != 0 {
			optional, _, tag_error := retained_proc_optional_tag(definition, next, &report)
			if tag_error == .Uncovered_Construct {return false, .None}
			if tag_error != .None {return false, tag_error}
			if optional == .Both {return false, .None}
			if optional != .None {
				if results != 2 || second_result == 0 {return false, .None}
				if optional == .Allocator_Error || !second_polymorphic {
					independent, independent_error := retained_generic_default_independent(definition, second_result, &header)
					if independent_error != .None || !independent {return independent, independent_error}
					nested := definition
					nested.node, nested.expected_type, nested.diagnostics = second_result, 0, nil
					local_report: Uncovered_Report
					type, type_error := retained_resolve_type(nested, &local_report)
					if type_error == .Uncovered_Construct || type_error == .Unresolved {return false, .None}
					if type_error != .None {return false, type_error}
					if optional == .Boolean {
						class, class_error := retained_value_class(data.artifact, type)
						if class_error == .Invalid_Kind {return false, .None}
						if class_error != .None {return false, class_error}
						if class != .Bool {return false, .None}
					} else {
						allocator_error, allocator_error_error := retained_runtime_type(definition, .Allocator_Error)
						if allocator_error_error == .Unresolved || allocator_error_error == .Invalid_Kind {return false, .None}
						if allocator_error_error != .None {return false, allocator_error_error}
						equal, equal_error := types_equal(data.artifact, type, allocator_error)
						if equal_error != .None {return false, equal_error}
						if !equal {return false, .None}
					}
				}
			}
			next, next_error = syntax.next_sibling(definition.tree, next)
			if next_error != .None {return false, .Invalid_Value}
			if next != 0 {return false, .None}
		}
	}
	if variadic != nil {variadic^ = saw_variadic}
	return true, .None
}

@(require_results)
retained_check_generic_header :: proc(input: Retained_Check_Input, owner: Symbol_ID, report: ^Uncovered_Report) -> (bool, Error) {
	if _, input_error := retained_check_node(input, report); input_error != .None {return false, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	owner_kind, owner_error := symbol_kind(data.artifact, owner)
	if owner_error != .None {return false, owner_error}
	if owner_kind != .Procedure {return false, .None}
	entry, found, entry_error := retained_generic_declaration(data, owner)
	if entry_error != .None {return false, entry_error}
	if !found || entry.variable || entry.declaring_scope != entry.file_scope || entry.collected.value_index != 0 {
		return false, .None
	}
	file_index := -1
	for file, index in input.declaration_files {
		if file.file != entry.collected.file {continue}
		if file_index >= 0 {return false, .Invalid_Value}
		file_index = index
	}
	if file_index < 0 {return false, .None}
	declaration_input, context_error := retained_declaration_input(input, entry, input.declaration_files[file_index], report)
	if context_error != .None {return false, context_error}
	declaration, declaration_error := syntax.node(declaration_input.tree, entry.collected.declaration)
	if declaration_error != .None {return false, .Invalid_Value}
	if declaration.kind != .Value_Declaration || declaration.parent != 1 {return false, .None}
	name_count := 0
	declaration_name := syntax.Node_ID(0)
	for child, child_error := syntax.first_child(declaration_input.tree, entry.collected.declaration); child != 0; {
		if child_error != .None {return false, .Invalid_Value}
		node, node_error := syntax.node(declaration_input.tree, child)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Name {name_count += 1; declaration_name = child}
		child, child_error = syntax.next_sibling(declaration_input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	if name_count != 1 {return false, .None}
	name_info, name_info_error := syntax.node(declaration_input.tree, declaration_name)
	view, view_error := source.view(declaration_input.snapshot)
	owner_name, owner_name_error := symbol_name(data.artifact, owner)
	if name_info_error != .None || view_error != .None || owner_name_error != .None ||
	   name_info.span.file != view.file || name_info.span.end < name_info.span.start ||
	   name_info.span.end > u64(len(view.text)) {return false, .Invalid_Value}
	if owner_name != view.text[int(name_info.span.start):int(name_info.span.end)] {return false, .None}
	type_node := syntax.Node_ID(0)
	value, value_error := retained_declaration_value_node(declaration_input, entry.collected, &type_node, report)
	if value_error != .None {return false, value_error}
	if type_node != 0 {return false, .None}
	inner, expression, shape_error := retained_builtin_unparen(declaration_input.tree, value)
	if shape_error != .None {return false, shape_error}
	if expression.kind != .Procedure_Expression {return false, .None}
	signature, signature_error := syntax.first_child(declaration_input.tree, inner)
	if signature_error != .None || signature == 0 {return false, .Invalid_Value}
	signature_node, signature_node_error := syntax.node(declaration_input.tree, signature)
	if signature_node_error != .None {return false, .Invalid_Value}
	if signature_node.kind != .Procedure_Type {return false, .None}
	body, body_error := syntax.next_sibling(declaration_input.tree, signature)
	if body_error != .None || body == 0 {return false, .Invalid_Value}
	body_node, body_node_error := syntax.node(declaration_input.tree, body)
	after_body, after_body_error := syntax.next_sibling(declaration_input.tree, body)
	if body_node_error != .None || after_body_error != .None {return false, .Invalid_Value}
	if after_body != 0 {return false, .None}
	body_block := body
	if body_node.kind == .Region {
		block, block_error := syntax.first_child(declaration_input.tree, body)
		if block_error != .None || block == 0 {return false, .Invalid_Value}
		after_block, after_block_error := syntax.next_sibling(declaration_input.tree, block)
		body_node, body_node_error = syntax.node(declaration_input.tree, block)
		if after_block_error != .None || body_node_error != .None {return false, .Invalid_Value}
		if after_block != 0 {return false, .None}
		body_block = block
	}
	if body_node.kind != .Block_Statement {return false, .None}
	operator, operator_error := syntax.first_child(declaration_input.tree, signature)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(declaration_input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return false, .Invalid_Value}
	operator_token, operator_token_error := syntax.token(declaration_input.tree, operator_node.tokens.start)
	if operator_token_error != .None || operator_token.span != operator_node.span ||
	   operator_token.kind != .Kw_Proc {return false, .Invalid_Value}
	parameters, parameters_error := syntax.next_sibling(declaration_input.tree, operator)
	if parameters_error != .None || parameters == 0 {return false, .Invalid_Value}
	parameters_node, parameters_node_error := syntax.node(declaration_input.tree, parameters)
	after_parameters, after_parameters_error := syntax.next_sibling(declaration_input.tree, parameters)
	if parameters_node_error != .None || after_parameters_error != .None {return false, .Invalid_Value}
	if parameters_node.kind != .Parameter_List {return false, .None}
	result := syntax.Node_ID(0)
	if after_parameters != 0 {
		arrow, arrow_error := syntax.node(declaration_input.tree, after_parameters)
		if arrow_error != .None {return false, .Invalid_Value}
		if arrow.kind != .Operator || u64(arrow.tokens.end) != u64(arrow.tokens.start) + 1 {return false, .None}
		token, token_error := syntax.token(declaration_input.tree, arrow.tokens.start)
		if token_error != .None {return false, .Invalid_Value}
		if token.kind != .Arrow || token.span != arrow.span {return false, .None}
		result, parameters_error = syntax.next_sibling(declaration_input.tree, after_parameters)
		if parameters_error != .None || result == 0 {return false, .Invalid_Value}
		result_node, result_error := syntax.node(declaration_input.tree, result)
		after_result, after_result_error := syntax.next_sibling(declaration_input.tree, result)
		if result_error != .None || after_result_error != .None {return false, .Invalid_Value}
		if result_node.kind != .Result_List || after_result != 0 {return false, .None}
	}
	header := Retained_Generic_Header{}
	if declaration_input.diagnostics != nil {header.diagnostic_report = report}
	defer delete(header.names)
	part, part_error := syntax.first_child(declaration_input.tree, parameters)
	if part_error != .None {return false, .Invalid_Value}
	for part != 0 {
		part_node, part_node_error := syntax.node(declaration_input.tree, part)
		if part_node_error != .None {return false, .Invalid_Value}
		if part_node.kind != .Parameter_Declaration {return false, .None}
		names, names_error := syntax.first_child(declaration_input.tree, part)
		if names_error != .None || names == 0 {return false, .Invalid_Value}
		names_node, names_node_error := syntax.node(declaration_input.tree, names)
		any_int := false
		if names_node_error == .None && names_node.kind == .Parameter_Prefix_List {
			info, info_error := retained_proc_part_type(declaration_input, part, false, report)
			if info_error == .Uncovered_Construct {return false, .None}
			if info_error != .None {return false, info_error}
			if !info.any_int || info.variadic || info.c_vararg || info.using_param || info.default_node != 0 {
				return false, .None
			}
			any_int = true
			names, names_error = syntax.next_sibling(declaration_input.tree, names)
			if names_error != .None || names == 0 {return false, .Invalid_Value}
			names_node, names_node_error = syntax.node(declaration_input.tree, names)
		}
		if names_node_error != .None {return false, .Invalid_Value}
		if names_node.kind != .Name_List {return false, .None}
		colon, colon_error := syntax.next_sibling(declaration_input.tree, names)
		if colon_error != .None {return false, .Invalid_Value}
		if colon == 0 {return false, .None}
		colon_node, colon_node_error := syntax.node(declaration_input.tree, colon)
		if colon_node_error != .None || colon_node.kind != .Operator ||
		   u64(colon_node.tokens.end) != u64(colon_node.tokens.start) + 1 {return false, .Invalid_Value}
		colon_token, colon_token_error := syntax.token(declaration_input.tree, colon_node.tokens.start)
		if colon_token_error != .None || colon_token.span != colon_node.span || colon_token.kind != .Colon {
			return false, .Invalid_Value
		}
		value_type, type_error := syntax.next_sibling(declaration_input.tree, colon)
		if type_error != .None || value_type == 0 {return false, .Invalid_Value}
		after_type, after_type_error := syntax.next_sibling(declaration_input.tree, value_type)
		if after_type_error != .None {return false, .Invalid_Value}
		if after_type != 0 {return false, .None}
		name, name_error := syntax.first_child(declaration_input.tree, names)
		if name_error != .None || name == 0 {return false, .Invalid_Value}
		parameter_name := name
		parameter_count := 0
		for name != 0 {
			name_node, name_node_error := syntax.node(declaration_input.tree, name)
			if name_node_error != .None {return false, .Invalid_Value}
			actual := name
			if name_node.kind == .Polymorphic_Name {
				dollar, dollar_error := syntax.first_child(declaration_input.tree, name)
				if dollar_error != .None || dollar == 0 {return false, .Invalid_Value}
				dollar_node, dollar_node_error := syntax.node(declaration_input.tree, dollar)
				if dollar_node_error != .None || dollar_node.kind != .Operator ||
				   u64(dollar_node.tokens.end) != u64(dollar_node.tokens.start) + 1 {return false, .Invalid_Value}
				dollar_token, dollar_token_error := syntax.token(declaration_input.tree, dollar_node.tokens.start)
				if dollar_token_error != .None || dollar_token.span != dollar_node.span || dollar_token.kind != .Dollar {
					return false, .Invalid_Value
				}
				actual, dollar_error = syntax.next_sibling(declaration_input.tree, dollar)
				if dollar_error != .None || actual == 0 {return false, .Invalid_Value}
				after, after_error := syntax.next_sibling(declaration_input.tree, actual)
				if after_error != .None || after != 0 {return false, .Invalid_Value}
				header.polymorphic = true
			} else if name_node.kind != .Name {return false, .None}
			if add_error := retained_generic_header_name(declaration_input, actual, false, &header); add_error != .None {
				return false, add_error
			}
			parameter_count += 1
			name, name_error = syntax.next_sibling(declaration_input.tree, name)
			if name_error != .None {return false, .Invalid_Value}
		}
		known, known_error := retained_generic_header_type(declaration_input, value_type, &header, 0)
		if known_error != .None {return false, known_error}
		if !known {return header.diagnostic_recorded, .None}
		if any_int {
			if parameter_count != 1 {return false, .None}
			poly_name, is_poly, poly_error := retained_generic_any_int_header_type(declaration_input, value_type, &header)
			if poly_error != .None {return false, poly_error}
			if is_poly {
				parameter_node, parameter_error := syntax.node(declaration_input.tree, parameter_name)
				if parameter_error != .None || parameter_node.kind != .Name {return false, .None}
				header.any_int_count += 1
				header.any_int_name, header.any_int_span = poly_name, parameter_node.span
			} else {
				nested := declaration_input
				nested.node, nested.diagnostics = value_type, nil
				local_report: Uncovered_Report
				type, type_error := retained_resolve_type(nested, &local_report)
				if type_error == .Uncovered_Construct || type_error == .Unresolved {return false, .None}
				if type_error != .None {return false, type_error}
				valid, valid_error := is_any_int_parameter_type(data.artifact, type)
				if valid_error != .None {return false, valid_error}
				if !valid {return false, .None}
			}
		}
		part, part_error = syntax.next_sibling(declaration_input.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	if result != 0 {
		if header.duplicate_count != 0 || header.any_int_count != 0 {return false, .None}
		empty_loop, loop_error := retained_generic_return_empty_loop(declaration_input.tree, body_block)
		if loop_error != .None {return false, loop_error}
		if !empty_loop {return false, .None}
		result_type, result_type_error := syntax.first_child(declaration_input.tree, result)
		if result_type_error != .None || result_type == 0 {return false, .Invalid_Value}
		after_value, after_value_error := syntax.next_sibling(declaration_input.tree, result_type)
		if after_value_error != .None {return false, .Invalid_Value}
		if after_value != 0 {return false, .None}
		return retained_generic_return_error(declaration_input, result_type, &header)
	}
	if header.polymorphic && header.duplicate_count == 0 && header.any_int_count == 1 && input.diagnostics != nil {
		prefix := "A parameter with '#any_int' must be an integer, got $"
		if len(header.any_int_name) > max(int) - len(prefix) {return false, .Too_Large}
		text := make([]u8, len(prefix) + len(header.any_int_name), input.scratch)
		if text == nil {return false, .Allocation_Failed}
		defer delete(text, input.scratch)
		at := copy(text, prefix)
		copy(text[at:], header.any_int_name)
		error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM010", severity = .Error, primary = header.any_int_span, message = string(text),
		})
		return error == .None, error
	}
	if header.any_int_count != 0 {return false, .None}
	if !header.polymorphic || header.duplicate_count != 1 || input.diagnostics == nil {return false, .None}
	messages: [1]diagnostic.Message
	labels: [1]diagnostic.Label
	text := make([]u8, len(header.duplicate_name) + 128, input.scratch)
	if text == nil {return false, .Allocation_Failed}
	defer delete(text, input.scratch)
	count, check_error := check_name_redeclaration(header.duplicate_name, header.duplicate, header.previous, messages[:], labels[:], text)
	if check_error != .None {return false, check_error}
	if count != 1 {return false, .Invalid_Value}
	if record_error := retained_record_diagnostic(input.diagnostics, messages[0]); record_error != .None {
		return false, record_error
	}
	return true, .None
}
