package semantic

import "../source"
import "../syntax"
import "../target"

@(private="package", require_results)
retained_struct_type :: proc(artifact: Artifact, members: Scope_ID, packed := false, raw_union := false) -> (Type_ID, Error) {
	id, error := artifact_struct(artifact, members)
	if error != .None {return 0, error}
	data := (^Artifact_Data)(artifact)
	data.types[int(id) - 1].retained_struct = true
	data.types[int(id) - 1].retained_struct_packed = packed
	data.types[int(id) - 1].retained_struct_raw_union = raw_union
	return id, .None
}

@(private="package", require_results)
retained_struct_members_equal :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info, shape: bool) -> bool {
	if !a.retained_struct || !b.retained_struct ||
	   a.retained_struct_packed != b.retained_struct_packed ||
	   a.retained_struct_raw_union != b.retained_struct_raw_union {return false}
	_, a_policy := find_policy(data, a_id)
	_, b_policy := find_policy(data, b_id)
	if a_policy || b_policy {return false}
	ai, bi := 0, 0
	for {
		for ai < len(data.symbols) && data.symbols[ai].scope != a.members {ai += 1}
		for bi < len(data.symbols) && data.symbols[bi].scope != b.members {bi += 1}
		if ai == len(data.symbols) || bi == len(data.symbols) {
			return ai == len(data.symbols) && bi == len(data.symbols)
		}
		left, right := data.symbols[ai], data.symbols[bi]
		if left.kind != .Variable || right.kind != .Variable ||
		   member_name(data, left) != member_name(data, right) {
			return false
		}
		if shape {
			if !shape_equal(data, left.type, right.type) {return false}
		} else if !operands_equal(data, left.type, right.type) {
			return false
		}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_struct_raw_extent :: proc "contextless" (data: ^Artifact_Data, info: Type_Info, description: target.Description, depth: int) -> (u64, u64, Error) {
	size, alignment := u64(0), u64(1)
	for symbol in data.symbols {
		if symbol.scope != info.members || symbol.kind != .Variable {continue}
		field_size, field_align, error := extent_rec(data, symbol.type, description, depth)
		if error != .None {return 0, 0, error}
		if field_size > size {size = field_size}
		if !info.retained_struct_packed && field_align > alignment {alignment = field_align}
	}
	rounded, error := align_up(size, alignment)
	if error != .None {return 0, 0, error}
	return rounded, alignment, .None
}

@(private="package", require_results)
retained_struct_tags :: proc(input: Retained_Check_Input, tags: syntax.Node_ID, report: ^Uncovered_Report) -> (packed, raw_union: bool, error: Error) {
	tag, tag_error := syntax.first_child(input.tree, tags)
	if tag_error != .None {return false, false, .Invalid_Value}
	for tag != 0 {
		spelling, has_argument, name_error := retained_aggregate_tag_name(input, tag)
		if name_error != .None {return false, false, name_error}
		uncovered := input
		uncovered.node = tag
		if has_argument {return false, false, retained_uncovered_node(uncovered, report)}
		switch spelling {
		case "packed":
			if packed {return false, false, retained_uncovered_node(uncovered, report)}
			packed = true
		case "raw_union":
			if raw_union {return false, false, retained_uncovered_node(uncovered, report)}
			raw_union = true
		case:
			return false, false, retained_uncovered_node(uncovered, report)
		}
		tag, tag_error = syntax.next_sibling(input.tree, tag)
		if tag_error != .None {return false, false, .Invalid_Value}
	}
	return packed, raw_union, .None
}

@(private="package", require_results)
retained_struct_field_type :: proc(input: Retained_Check_Input, field: syntax.Node_ID, report: ^Uncovered_Report) -> (syntax.Node_ID, Error) {
	node, error := syntax.node(input.tree, field)
	if error != .None {return 0, .Invalid_Value}
	uncovered := input
	uncovered.node = field
	if node.kind != .Field_Declaration {return 0, retained_uncovered_node(uncovered, report)}
	names, names_error := syntax.first_child(input.tree, field)
	if names_error != .None || names == 0 {return 0, .Invalid_Value}
	names_node, names_node_error := syntax.node(input.tree, names)
	if names_node_error != .None {return 0, .Invalid_Value}
	if names_node.kind != .Name_List {return 0, retained_uncovered_node(uncovered, report)}
	first_name, first_name_error := syntax.first_child(input.tree, names)
	if first_name_error != .None || first_name == 0 {return 0, .Invalid_Value}
	colon, colon_error := syntax.next_sibling(input.tree, names)
	if colon_error != .None || colon == 0 {return 0, .Invalid_Value}
	colon_node, colon_node_error := syntax.node(input.tree, colon)
	type_node, type_error := syntax.next_sibling(input.tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator || type_error != .None || type_node == 0 {
		return 0, .Invalid_Value
	}
	extra, extra_error := syntax.next_sibling(input.tree, type_node)
	if extra_error != .None {return 0, .Invalid_Value}
	if extra != 0 {return 0, retained_uncovered_node(uncovered, report)}
	return type_node, .None
}

@(private="package", require_results)
retained_struct_add_field :: proc(input: Retained_Check_Input, field: syntax.Node_ID, members: Scope_ID, field_type: Type_ID, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return .Invalid_Value}
	names, names_error := syntax.first_child(input.tree, field)
	if names_error != .None || names == 0 {return .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None {return .Invalid_Value}
	for name != 0 {
		name_node, node_error := syntax.node(input.tree, name)
		if node_error != .None || name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
			return .Invalid_Value
		}
		if name_node.kind != .Name {
			uncovered := input
			uncovered.node = name
			return retained_uncovered_node(uncovered, report)
		}
		spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
		if len(spelling) == 0 {return .Invalid_Value}
		if !is_blank(spelling) {
			for previous in artifact.symbols {
				if previous.scope == members && member_name(artifact, previous) == spelling {
					uncovered := input
					uncovered.node = name
					return retained_uncovered_node(uncovered, report)
				}
			}
		}
		_, symbol_error := artifact_symbol(data.artifact, spelling, members, .Variable, field_type, false, name_node.span)
		if symbol_error != .None {return symbol_error}
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return .Invalid_Value}
	}
	return .None
}
