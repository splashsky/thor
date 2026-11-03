package semantic

import "../source"
import "../syntax"

Collected_Declaration :: struct {
	symbol: Symbol_ID,
	file: source.File_ID,
	declaration: syntax.Node_ID,
	value_index: int,
}

Collection_Result :: struct {
	count: int,
	uncovered: int,
	first: syntax.Node_Ref,
	first_kind: syntax.Kind,
}

@(require_results)
collect_file_declarations :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, snapshot: source.Snapshot, tree: syntax.Tree, declarations: []Collected_Declaration) -> (result: Collection_Result, error: Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {return {}, data_error}
	if package_scope == 0 || u64(package_scope) > u64(len(data.scopes)) ||
	   file_scope == 0 || u64(file_scope) > u64(len(data.scopes)) ||
	   data.scopes[int(package_scope) - 1].kind != .Package ||
	   data.scopes[int(file_scope) - 1].kind != .File ||
	   data.scopes[int(file_scope) - 1].parent != package_scope {
		return {}, .Invalid_Scope
	}
	view, source_error := source.view(snapshot)
	root, root_error := syntax.node(tree, 1)
	if source_error != .None || root_error != .None || root.kind != .File ||
	   root.span.file != view.file || root.span.start != 0 || root.span.end != u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	item, item_error := syntax.first_child(tree, 1)
	if item_error != .None {return {}, .Invalid_Value}
	for item != 0 {
		node, node_error := syntax.node(tree, item)
		if node_error != .None {return result, .Invalid_Value}
		#partial switch node.kind {
		case .File_Tag, .Package_Clause, .Empty_Statement:
		case .Value_Declaration:
			kind := Symbol_Kind.Variable
			child, child_error := syntax.first_child(tree, item)
			if child_error != .None {return result, .Invalid_Value}
			for child != 0 {
				part, part_error := syntax.node(tree, child)
				if part_error != .None {return result, .Invalid_Value}
				if part.kind == .Value_Region {
					if part.tokens.start == 0 {return result, .Invalid_Value}
					marker, marker_error := syntax.token(tree, syntax.Token_Index(int(part.tokens.start) - 1))
					if marker_error != .None {return result, .Invalid_Value}
					if marker.kind == .Colon {
						kind = .Constant
					} else if marker.kind != .Assign {
						return result, .Invalid_Value
					}
				} else if part.kind != .Name && part.kind != .Type_Region {
					return result, .Invalid_Value
				}
				child, child_error = syntax.next_sibling(tree, child)
				if child_error != .None {return result, .Invalid_Value}
			}
			child, child_error = syntax.first_child(tree, item)
			if child_error != .None {return result, .Invalid_Value}
			value_index := 0
			for child != 0 {
				part, part_error := syntax.node(tree, child)
				if part_error != .None {return result, .Invalid_Value}
				if part.kind == .Name {
					if result.count >= len(declarations) {return result, .Exhausted}
					if part.span.file != view.file || part.span.end < part.span.start || part.span.end > u64(len(view.text)) {
						return result, .Invalid_Value
					}
					name := view.text[int(part.span.start):int(part.span.end)]
					symbol, symbol_error := artifact_symbol(artifact, name, package_scope, kind, 0, false, part.span)
					if symbol_error != .None {return result, symbol_error}
					declarations[result.count] = {symbol, view.file, item, value_index}
					result.count += 1
					value_index += 1
				}
				child, child_error = syntax.next_sibling(tree, child)
				if child_error != .None {return result, .Invalid_Value}
			}
		case:
			if result.uncovered == 0 {
				result.first = {item, node.span}
				result.first_kind = node.kind
			}
			result.uncovered += 1
		}
		item, item_error = syntax.next_sibling(tree, item)
		if item_error != .None {return result, .Invalid_Value}
	}
	return result, .None
}
