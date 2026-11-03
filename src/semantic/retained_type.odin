package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Type_Frame :: struct {
	kind: syntax.Kind,
	node: syntax.Node_ID,
	value: syntax.Node_ID,
	key: Type_ID,
	members: Scope_ID,
	count: u64,
}

@(private="package", require_results)
retained_resolve_type :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Type_ID, Error) {
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return 0, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	_, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return 0, .Invalid_Value}
	frames := make([dynamic]Retained_Type_Frame, 0, 0, input.scratch)
	defer delete(frames)
	current := input.node
	result := Type_ID(0)
	for {
		if result != 0 {
			if len(frames) == 0 {return result, .None}
			frame := &frames[len(frames) - 1]
			if frame.kind == .Map_Type && frame.key == 0 {
				frame.key = result
				current = frame.value
				result = 0
				continue
			}
			if frame.kind == .Bit_Set_Type && frame.key == 0 && frame.value != 0 {
				frame.key = result
				current = frame.value
				result = 0
				continue
			}
			error: Error
			#partial switch frame.kind {
			case .Pointer_Type: result, error = artifact_pointer(data.artifact, result)
			case .Multi_Pointer_Type: result, error = artifact_multi_pointer(data.artifact, result)
			case .Slice_Type: result, error = artifact_slice(data.artifact, result)
			case .Dynamic_Array_Type: result, error = retained_dynamic_array(data.artifact, result)
			case .Array_Type: result, error = artifact_array(data.artifact, result, frame.count)
			case .Enum_Type:
				enum_input := input
				enum_input.node = frame.node
				result, error = retained_enum_fields(enum_input, frame.value, result, report)
			case .Bit_Set_Type:
				element := frame.key if frame.key != 0 else result
				backing := result if frame.key != 0 else Type_ID(0)
				result, error = retained_enum_bit_set(data.artifact, element, backing, input.description, input.scratch)
				if error == .Invalid_Type || error == .Invalid_Kind || error == .Invalid_Value ||
				   error == .Overflow || error == .Too_Small || error == .Truncates {
					uncovered := input
					uncovered.node = frame.node
					return 0, retained_uncovered_node(uncovered, report)
				}
			case .Union_Type:
				variant_node, variant_node_error := syntax.node(input.tree, frame.value)
				if variant_node_error != .None {return 0, .Invalid_Value}
				variant_error := retained_union_add(data.artifact, frame.members, result, variant_node.span)
				if variant_error == .Invalid_Value {
					uncovered := input
					uncovered.node = frame.value
					return 0, retained_uncovered_node(uncovered, report)
				}
				if variant_error != .None {return 0, variant_error}
				next, next_error := syntax.next_sibling(input.tree, frame.value)
				if next_error != .None {return 0, .Invalid_Value}
				if next != 0 {
					frame.value = next
					current = next
					result = 0
					continue
				}
				result, error = retained_union_type(data.artifact, frame.members)
			case .Struct_Type:
				field_error := retained_struct_add_field(input, frame.value, frame.members, result, report)
				if field_error != .None {return 0, field_error}
				next, next_error := syntax.next_sibling(input.tree, frame.value)
				if next_error != .None {return 0, .Invalid_Value}
				if next != 0 {
					type_node, type_error := retained_struct_field_type(input, next, report)
					if type_error != .None {return 0, type_error}
					frame.value = next
					current = type_node
					result = 0
					continue
				}
				result, error = retained_struct_type(data.artifact, frame.members)
			case .Map_Type:
				covered, key_error := retained_map_key_covered(data.artifact, frame.key)
				if key_error != .None {return 0, key_error}
				if !covered {
					uncovered := input
					uncovered.node = frame.node
					return 0, retained_uncovered_node(uncovered, report)
				}
				result, error = artifact_map(data.artifact, frame.key, result)
			case: return 0, .Invalid_Value
			}
			if error != .None {return 0, error}
			resize(&frames, len(frames) - 1)
			continue
		}
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return 0, .Invalid_Value}
		#partial switch node.kind {
		case .Identifier_Expression:
			if node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
				return 0, .Invalid_Value
			}
			name := view.text[int(node.span.start):int(node.span.end)]
			symbol, lookup_error := lookup_name(data.artifact, input.scope, name)
			if lookup_error != .None && lookup_error != .Unresolved {return 0, lookup_error}
			if lookup_error == .None {
				kind, kind_error := symbol_kind(data.artifact, symbol)
				if kind_error != .None {return 0, kind_error}
				if kind == .Type_Name {
					type_error: Error
					result, type_error = symbol_type(data.artifact, symbol)
					if type_error != .None {return 0, type_error}
				}
			}
			if result == 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
		case .Type_Region, .Parenthesized_Expression:
			child, child_error := syntax.first_child(input.tree, current)
			if child_error != .None || child == 0 {return 0, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, child)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			current = child
		case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Dynamic_Array_Type:
			first, first_error := syntax.first_child(input.tree, current)
			if first_error != .None || first == 0 {return 0, .Invalid_Value}
			prefix, prefix_error := syntax.node(input.tree, first)
			if prefix_error != .None {return 0, .Invalid_Value}
			if node.kind == .Pointer_Type && prefix.kind != .Operator ||
			   node.kind != .Pointer_Type && prefix.kind != .Type_Parameters {
				return 0, .Invalid_Value
			}
			if node.kind != .Pointer_Type {
				marker, marker_error := syntax.first_child(input.tree, first)
				if marker_error != .None {return 0, .Invalid_Value}
				if node.kind == .Slice_Type && marker != 0 || node.kind != .Slice_Type && marker == 0 {
					return 0, .Invalid_Value
				}
				if marker != 0 {
					marker_node, marker_node_error := syntax.node(input.tree, marker)
					next, next_error := syntax.next_sibling(input.tree, marker)
					if marker_node_error != .None || next_error != .None || marker_node.kind != .Operator || next != 0 {
						return 0, .Invalid_Value
					}
				}
			}
			element, element_error := syntax.next_sibling(input.tree, first)
			if element_error != .None || element == 0 {return 0, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, element)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = node.kind})
			current = element
		case .Array_Type:
			parameters, parameters_error := syntax.first_child(input.tree, current)
			if parameters_error != .None || parameters == 0 {return 0, .Invalid_Value}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			element, element_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
			   element_error != .None || element == 0 {
				return 0, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(input.tree, element)
			count_node, count_error := syntax.first_child(input.tree, parameters)
			if next_error != .None || next != 0 || count_error != .None || count_node == 0 {
				return 0, .Invalid_Value
			}
			count_next, count_next_error := syntax.next_sibling(input.tree, count_node)
			if count_next_error != .None || count_next != 0 {return 0, .Invalid_Value}
			count_input := input
			count_input.node = count_node
			count_input.expected_type = 0
			operand, operand_error := check_retained_expression(count_input, report)
			if operand_error != .None {return 0, operand_error}
			count, covered, value_error := retained_array_count(input, operand)
			if value_error != .None {return 0, value_error}
			if !covered {return 0, retained_uncovered_node(count_input, report)}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Array_Type, count = count})
			current = element
		case .Enum_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			next, next_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || next_error != .None || next == 0 {
				return 0, .Invalid_Value
			}
			next_node, next_node_error := syntax.node(input.tree, next)
			if next_node_error != .None {return 0, .Invalid_Value}
			if next_node.kind == .Field_List {
				after, after_error := syntax.next_sibling(input.tree, next)
				if after_error != .None || after != 0 {return 0, .Invalid_Value}
				base, base_error := retained_typed_basic(data.artifact, .Int)
				if base_error != .None {return 0, base_error}
				enum_input := input
				enum_input.node = current
				result, base_error = retained_enum_fields(enum_input, next, base, report)
				if base_error != .None {return 0, base_error}
				continue
			}
			fields, fields_error := syntax.next_sibling(input.tree, next)
			if fields_error != .None || fields == 0 {return 0, .Invalid_Value}
			fields_node, fields_node_error := syntax.node(input.tree, fields)
			after, after_error := syntax.next_sibling(input.tree, fields)
			if fields_node_error != .None || after_error != .None {return 0, .Invalid_Value}
			if fields_node.kind != .Field_List || after != 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Enum_Type, node = current, value = fields})
			current = next
		case .Bit_Set_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			parameters, parameters_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || parameters_error != .None || parameters == 0 {
				return 0, .Invalid_Value
			}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			after, after_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters || after_error != .None || after != 0 {
				return 0, .Invalid_Value
			}
			element, element_error := syntax.first_child(input.tree, parameters)
			if element_error != .None || element == 0 {return 0, .Invalid_Value}
			separator, separator_error := syntax.next_sibling(input.tree, element)
			if separator_error != .None {return 0, .Invalid_Value}
			backing := syntax.Node_ID(0)
			if separator != 0 {
				separator_node, separator_node_error := syntax.node(input.tree, separator)
				backing, separator_error = syntax.next_sibling(input.tree, separator)
				if separator_node_error != .None || separator_node.kind != .Operator || separator_error != .None || backing == 0 {
					return 0, .Invalid_Value
				}
				after_backing, after_backing_error := syntax.next_sibling(input.tree, backing)
				if after_backing_error != .None || after_backing != 0 {return 0, .Invalid_Value}
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Bit_Set_Type, node = current, value = backing})
			current = element
		case .Map_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			parameters, parameters_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || parameters_error != .None || parameters == 0 {
				return 0, .Invalid_Value
			}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			value, value_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters || value_error != .None || value == 0 {
				return 0, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(input.tree, value)
			key, key_error := syntax.first_child(input.tree, parameters)
			if next_error != .None || next != 0 || key_error != .None {return 0, .Invalid_Value}
			if key == 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			key_next, key_next_error := syntax.next_sibling(input.tree, key)
			if key_next_error != .None || key_next != 0 {return 0, .Invalid_Value}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Map_Type, node = current, value = value})
			current = key
		case .Union_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			fields, fields_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || fields_error != .None || fields == 0 {
				return 0, .Invalid_Value
			}
			fields_node, fields_node_error := syntax.node(input.tree, fields)
			if fields_node_error != .None {return 0, .Invalid_Value}
			if fields_node.kind != .Field_List {
				uncovered := input
				uncovered.node = fields
				return 0, retained_uncovered_node(uncovered, report)
			}
			next, next_error := syntax.next_sibling(input.tree, fields)
			variant, variant_error := syntax.first_child(input.tree, fields)
			if next_error != .None || next != 0 || variant_error != .None {return 0, .Invalid_Value}
			members, scope_error := artifact_scope(data.artifact, input.scope, .Block)
			if scope_error != .None {return 0, scope_error}
			if variant == 0 {
				result, scope_error = retained_union_type(data.artifact, members)
				if scope_error != .None {return 0, scope_error}
				continue
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Union_Type, value = variant, members = members})
			current = variant
		case .Struct_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			fields, fields_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || fields_error != .None || fields == 0 {
				return 0, .Invalid_Value
			}
			fields_node, fields_node_error := syntax.node(input.tree, fields)
			if fields_node_error != .None {return 0, .Invalid_Value}
			if fields_node.kind != .Field_List {
				uncovered := input
				uncovered.node = fields
				return 0, retained_uncovered_node(uncovered, report)
			}
			next, next_error := syntax.next_sibling(input.tree, fields)
			field, field_error := syntax.first_child(input.tree, fields)
			if next_error != .None || next != 0 || field_error != .None {return 0, .Invalid_Value}
			members, scope_error := artifact_scope(data.artifact, input.scope, .Block)
			if scope_error != .None {return 0, scope_error}
			if field == 0 {
				result, scope_error = retained_struct_type(data.artifact, members)
				if scope_error != .None {return 0, scope_error}
				continue
			}
			type_node, type_error := retained_struct_field_type(input, field, report)
			if type_error != .None {return 0, type_error}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Struct_Type, value = field, members = members})
			current = type_node
		case:
			uncovered := input
			uncovered.node = current
			return 0, retained_uncovered_node(uncovered, report)
		}
	}
}

@(private="package", require_results)
retained_map_key_covered :: proc(artifact: Artifact, id: Type_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	current := id
	for _ in 0..=len(data.types) {
		canonical, identity_error := type_identity(artifact, current)
		if identity_error != .None {return false, identity_error}
		info := data.types[int(canonical) - 1]
		#partial switch info.kind {
		case .Basic:
			return info.basic.untyped == .Invalid && info.basic.typed != .Invalid && info.basic.typed != .Any, .None
		case .Boolean, .Integer, .Float, .String, .CString, .Raw_Pointer, .Typeid,
		     .Pointer, .Multi_Pointer, .Proc:
			return true, .None
		case .Distinct:
			if info.elem_a == 0 {return false, .None}
			current = info.elem_a
		case:
			return false, .None
		}
	}
	return false, .Invalid_Type
}
