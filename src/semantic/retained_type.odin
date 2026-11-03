package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_resolve_type :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Type_ID, Error) {
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return 0, input_error}
	data := (^Retained_Checker_Data)(input.checker)
	_, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return 0, .Invalid_Value}
	wrappers := make([dynamic]syntax.Kind, 0, 0, input.scratch)
	defer delete(wrappers)
	current := input.node
	result := Type_ID(0)
	for {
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
			break
		case .Type_Region, .Parenthesized_Expression:
			child, child_error := syntax.first_child(input.tree, current)
			if child_error != .None || child == 0 {return 0, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, child)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			current = child
		case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type:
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
				if node.kind == .Slice_Type && marker != 0 || node.kind == .Multi_Pointer_Type && marker == 0 {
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
			if len(wrappers) == max(int) {return 0, .Too_Large}
			if reserve(&wrappers, len(wrappers) + 1) != nil {return 0, .Allocation_Failed}
			append(&wrappers, node.kind)
			current = element
		case:
			uncovered := input
			uncovered.node = current
			return 0, retained_uncovered_node(uncovered, report)
		}
		if result != 0 {break}
	}
	for i := len(wrappers) - 1; i >= 0; i -= 1 {
		error: Error
		#partial switch wrappers[i] {
		case .Pointer_Type: result, error = artifact_pointer(data.artifact, result)
		case .Multi_Pointer_Type: result, error = artifact_multi_pointer(data.artifact, result)
		case .Slice_Type: result, error = artifact_slice(data.artifact, result)
		case: return 0, .Invalid_Value
		}
		if error != .None {return 0, error}
	}
	return result, .None
}
