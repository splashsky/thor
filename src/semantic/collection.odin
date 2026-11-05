package semantic

import "../source"
import "../syntax"
import "../literal"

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
	binding_uncovered: int,
	binding_first: syntax.Node_Ref,
	binding_first_kind: syntax.Kind,
	uncovered_kinds: [int(syntax.Kind.Invalid) + 1]u64,
	uncovered_first: [int(syntax.Kind.Invalid) + 1]syntax.Node_Ref,
}

Text_Literal_Reader :: struct {
	user_data: rawptr,
	decode: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (result: literal.Text_Result, is_text: bool, error: Error),
}

Retained_Foreign_Import_Path :: struct {
	file: source.File_ID,
	declaration: syntax.Node_ID,
	path: string,
}

@(private="package", require_results)
private_declaration :: proc(tree: syntax.Tree, item: syntax.Node_ID, text: string, reader: Text_Literal_Reader, file_private: ^bool) -> (syntax.Node_ID, bool, Error) {
	list, list_error := syntax.first_child(tree, item)
	if list_error != .None || list == 0 {return 0, false, .Invalid_Value}
	declaration, declaration_error := syntax.next_sibling(tree, list)
	if declaration_error != .None || declaration == 0 {return 0, false, .Invalid_Value}
	next, next_error := syntax.next_sibling(tree, declaration)
	if next_error != .None {return 0, false, .Invalid_Value}
	decl, decl_error := syntax.node(tree, declaration)
	list_node, list_node_error := syntax.node(tree, list)
	if decl_error != .None || list_node_error != .None {return 0, false, .Invalid_Value}
	if next != 0 || decl.kind != .Value_Declaration || list_node.kind != .Attribute_List {
		return 0, false, .None
	}
	group, group_error := syntax.first_child(tree, list)
	if group_error != .None || group == 0 {return 0, false, .Invalid_Value}
	next, next_error = syntax.next_sibling(tree, group)
	if next_error != .None {return 0, false, .Invalid_Value}
	group_node, group_node_error := syntax.node(tree, group)
	if group_node_error != .None {return 0, false, .Invalid_Value}
	if next != 0 || group_node.kind != .Attribute_Group {return 0, false, .None}
	operator, operator_error := syntax.first_child(tree, group)
	if operator_error != .None || operator == 0 {return 0, false, .Invalid_Value}
	attribute, attribute_error := syntax.next_sibling(tree, operator)
	if attribute_error != .None || attribute == 0 {return 0, false, .Invalid_Value}
	next, next_error = syntax.next_sibling(tree, attribute)
	if next_error != .None {return 0, false, .Invalid_Value}
	if next != 0 {return 0, false, .None}
	value, value_error := syntax.node(tree, attribute)
	if value_error != .None {return 0, false, .Invalid_Value}
	argument := syntax.Node_ID(0)
	if value.kind == .Attribute_Argument_List {
		entry, entry_error := syntax.first_child(tree, attribute)
		if entry_error != .None {return 0, false, .Invalid_Value}
		if entry == 0 {return 0, false, .None}
		next, next_error = syntax.next_sibling(tree, entry)
		if next_error != .None {return 0, false, .Invalid_Value}
		entry_node, entry_node_error := syntax.node(tree, entry)
		if entry_node_error != .None {return 0, false, .Invalid_Value}
		if next != 0 || entry_node.kind != .Attribute_Entry {return 0, false, .None}
		name, name_error := syntax.first_child(tree, entry)
		if name_error != .None || name == 0 {return 0, false, .Invalid_Value}
		next, next_error = syntax.next_sibling(tree, name)
		if next_error != .None {return 0, false, .Invalid_Value}
		if next != 0 {
			argument, next_error = syntax.next_sibling(tree, next)
			if next_error != .None || argument == 0 {return 0, false, .Invalid_Value}
			next, next_error = syntax.next_sibling(tree, argument)
			if next_error != .None {return 0, false, .Invalid_Value}
			if next != 0 {return 0, false, .None}
		}
		value, value_error = syntax.node(tree, name)
		if value_error != .None {return 0, false, .Invalid_Value}
	}
	if value.kind != .Name {return 0, false, .None}
	if value.span.end < value.span.start || value.span.end > u64(len(text)) {
		return 0, false, .Invalid_Value
	}
	if text[int(value.span.start):int(value.span.end)] != "private" {return 0, false, .None}
	if argument != 0 {
		if reader.decode == nil {return 0, false, .None}
		region, region_error := syntax.node(tree, argument)
		if region_error != .None {return 0, false, .Invalid_Value}
		if region.kind != .Value_Region {return 0, false, .None}
		expression, expression_error := syntax.first_child(tree, argument)
		if expression_error != .None || expression == 0 {return 0, false, .Invalid_Value}
		next, next_error = syntax.next_sibling(tree, expression)
		if next_error != .None {return 0, false, .Invalid_Value}
		expression_node, node_error := syntax.node(tree, expression)
		if node_error != .None {return 0, false, .Invalid_Value}
		if next != 0 || expression_node.kind != .Literal_Expression ||
		   u64(expression_node.tokens.end) != u64(expression_node.tokens.start) + 1 {
			return 0, false, .None
		}
		token, token_error := syntax.token(tree, expression_node.tokens.start)
		if token_error != .None {return 0, false, .Invalid_Value}
		buffer: [7]u8
		decoded, is_text, decode_error := reader.decode(reader.user_data, token, buffer[:])
		if decode_error == .Too_Small {return 0, false, .None}
		if decode_error != .None {return 0, false, decode_error}
		if !is_text || token.kind == .Rune {return 0, false, .None}
		if decoded.has_errors || decoded.byte_count < 0 || decoded.byte_count > len(buffer) {return 0, false, .Invalid_Value}
		decoded_text := string(buffer[:decoded.byte_count])
		if decoded_text != "file" && decoded_text != "package" {return 0, false, .None}
		file_private^ = decoded_text == "file"
	}
	return declaration, true, .None
}

@(require_results)
collect_file_declarations :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, snapshot: source.Snapshot, tree: syntax.Tree, declarations: []Collected_Declaration, reader := Text_Literal_Reader{}) -> (result: Collection_Result, error: Error) {
	return collect_declaration_items(artifact, package_scope, file_scope, snapshot, tree, declarations, reader, nil, 1, false, false, false)
}

@(require_results)
collect_retained_file_declarations :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, snapshot: source.Snapshot, tree: syntax.Tree, declarations: []Collected_Declaration, reader := Text_Literal_Reader{}, foreign_paths: []Retained_Foreign_Import_Path = nil) -> (result: Collection_Result, error: Error) {
	return collect_declaration_items(artifact, package_scope, file_scope, snapshot, tree, declarations, reader, foreign_paths, 1, false, true, false)
}

@(require_results)
collect_retained_pending_file_declarations :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, snapshot: source.Snapshot, tree: syntax.Tree, declarations: []Collected_Declaration, reader := Text_Literal_Reader{}, foreign_paths: []Retained_Foreign_Import_Path = nil) -> (result: Collection_Result, error: Error) {
	return collect_declaration_items(artifact, package_scope, file_scope, snapshot, tree, declarations, reader, foreign_paths, 1, true, true, true)
}

@(require_results)
collect_retained_pending_file_foreign_declarations :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, snapshot: source.Snapshot, tree: syntax.Tree, declarations: []Collected_Declaration, pending: ^Retained_Pending_Foreign, reader := Text_Literal_Reader{}, foreign_paths: []Retained_Foreign_Import_Path = nil) -> (result: Collection_Result, error: Error) {
	if !retained_pending_foreign_valid(pending) {return {}, .Invalid_Value}
	return collect_declaration_items(artifact, package_scope, file_scope, snapshot, tree, declarations, reader, foreign_paths, 1, true, true, true, false, pending)
}

@(private="package")
record_collection_uncovered :: proc(result: ^Collection_Result, item: syntax.Node_ID, node: syntax.Node, binding := true) {
	if result.uncovered == 0 {
		result.first = {item, node.span}
		result.first_kind = node.kind
	}
	index := int(node.kind)
	if result.uncovered_kinds[index] == 0 {result.uncovered_first[index] = {item, node.span}}
	result.uncovered += 1
	result.uncovered_kinds[index] += 1
	if binding {
		if result.binding_uncovered == 0 {
			result.binding_first = {item, node.span}
			result.binding_first_kind = node.kind
		}
		result.binding_uncovered += 1
	}
}

@(private="package", require_results)
collect_declaration_items :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, snapshot: source.Snapshot, tree: syntax.Tree, declarations: []Collected_Declaration, reader: Text_Literal_Reader, foreign_paths: []Retained_Foreign_Import_Path, container: syntax.Node_ID, defer_when, retain_attributes, defer_import: bool, defer_expressions := false, pending_foreign: ^Retained_Pending_Foreign = nil) -> (result: Collection_Result, error: Error) {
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
	default_private, default_file_private := false, false
	if retain_attributes {
		supported: bool
		default_private, default_file_private, supported, error = retained_file_visibility(tree, view.text)
		if error != .None {return {}, error}
		if !supported {return {}, .Uncovered_Construct}
	}
	parent, parent_error := syntax.node(tree, container)
	if parent_error != .None || (container == 1 && parent.kind != .File) ||
	   (container != 1 && parent.kind != .Block_Statement) {return {}, .Invalid_Value}
	item, item_error := syntax.first_child(tree, container)
	if item_error != .None {return {}, .Invalid_Value}
	for item != 0 {
		node, node_error := syntax.node(tree, item)
		if node_error != .None {return result, .Invalid_Value}
		if retain_attributes {
			block, is_block, block_error := retained_foreign_block(tree, item)
			if block_error != .None {return result, block_error}
			if is_block {
				private, file_private, supported := false, false, true
				if node.kind == .Attributed_Declaration {
					list, list_error := syntax.first_child(tree, item)
					if list_error != .None || list == 0 {return result, .Invalid_Value}
					private, file_private, supported, error = retained_attributed_visibility(tree, list, view.text, reader)
					if error != .None {return result, error}
				}
				if !supported && pending_foreign != nil {
					child, child_error := syntax.first_child(tree, block)
					if child_error != .None {return result, .Invalid_Value}
					supported = true
					for child != 0 {
						part, part_error := syntax.node(tree, child)
						if part_error != .None {return result, .Invalid_Value}
						if part.kind != .Empty_Statement {supported = false; break}
						child, child_error = syntax.next_sibling(tree, child)
						if child_error != .None {return result, .Invalid_Value}
					}
				}
				if pending_foreign == nil || !supported {
					record_collection_uncovered(&result, item, node, !supported)
				}
				if supported {
					start := result.count
					count, _, collect_error := retained_collect_foreign_block(
						artifact, package_scope, file_scope, tree, view.text, reader, view.file, block,
						private, file_private, default_private, default_file_private, declarations[result.count:], &result, defer_when,
					)
					result.count += count
					if collect_error != .None {return result, collect_error}
					if pending_foreign != nil {
						if pending_error := retained_pending_foreign_block(pending_foreign, file_scope, tree, block, declarations[start:result.count]); pending_error != .None {
							return result, pending_error
						}
					}
				}
				item, item_error = syntax.next_sibling(tree, item)
				if item_error != .None {return result, .Invalid_Value}
				continue
			}
			foreign_decl, name_span, name, exported, matched, foreign_error := retained_foreign_import(tree, item, view.text, foreign_paths)
			if foreign_error != .None {return result, foreign_error}
			if matched {
				if name_span.file != view.file {return result, .Invalid_Value}
				if result.count >= len(declarations) {return result, .Exhausted}
				if pending_foreign != nil && pending_foreign.imports != nil &&
				   pending_foreign.import_count == len(pending_foreign.imports) {return result, .Exhausted}
				scope := package_scope if exported else file_scope
				symbol, symbol_error := artifact_symbol(artifact, name, scope, .Library_Name, 0, default_private, name_span)
				if symbol_error != .None {return result, symbol_error}
				declarations[result.count] = {symbol, view.file, foreign_decl, 0}
				if pending_foreign != nil && pending_foreign.imports != nil {
					pending_foreign.imports[pending_foreign.import_count] = {
						file_scope, {item, node.span}, declarations[result.count],
					}
					pending_foreign.import_count += 1
				} else {
					record_collection_uncovered(&result, item, node, false)
				}
				result.count += 1
				item, item_error = syntax.next_sibling(tree, item)
				if item_error != .None {return result, .Invalid_Value}
				continue
			}
		}
		declaration := item
		private := false
		file_private := false
		if node.kind == .Attributed_Declaration {
			matched: bool
			declaration, matched, error = private_declaration(tree, item, view.text, reader, &file_private)
			if error != .None {return result, error}
			if matched {
				node, node_error = syntax.node(tree, declaration)
				if node_error != .None {return result, .Invalid_Value}
				private = true
			} else if retain_attributes {
				list, list_error := syntax.first_child(tree, item)
				if list_error != .None || list == 0 {return result, .Invalid_Value}
				candidate, candidate_error := syntax.next_sibling(tree, list)
				if candidate_error != .None || candidate == 0 {return result, .Invalid_Value}
				next, next_error := syntax.next_sibling(tree, candidate)
				candidate_node, candidate_node_error := syntax.node(tree, candidate)
				if next_error != .None || next != 0 || candidate_node_error != .None {return result, .Invalid_Value}
				if defer_import && candidate_node.kind == .Import_Declaration {
					if pending_foreign == nil {record_collection_uncovered(&result, item, node, false)}
					item, item_error = syntax.next_sibling(tree, item)
					if item_error != .None {return result, .Invalid_Value}
					continue
				}
				supported: bool
				private, file_private, supported, error = retained_attributed_visibility(tree, list, view.text, reader)
				if error != .None {return result, error}
				if supported && candidate_node.kind == .Value_Declaration {
					declaration = candidate
					node, node_error = syntax.node(tree, declaration)
					if node_error != .None {return result, .Invalid_Value}
				} else {
					declaration = item
				}
			} else {
				declaration = item
			}
		}
		if defer_import && node.kind == .Import_Declaration {
			item, item_error = syntax.next_sibling(tree, item)
			if item_error != .None {return result, .Invalid_Value}
			continue
		}
		if !private {
			private, file_private = default_private, default_file_private
		}
		#partial switch node.kind {
		case .File_Tag, .Package_Clause, .Empty_Statement:
		case .When_Statement:
			if !defer_when {
				record_collection_uncovered(&result, item, node)
			}
		case .Expression_Statement:
			if !defer_expressions {record_collection_uncovered(&result, item, node, !defer_import)}
		case .Value_Declaration:
			kind := Symbol_Kind.Variable
			value_region := syntax.Node_ID(0)
			using_declaration := false
			child, child_error := syntax.first_child(tree, declaration)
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
						value_region = child
					} else if marker.kind != .Assign {
						return result, .Invalid_Value
					}
				} else if part.kind == .Operator && retain_attributes {
					if u64(part.tokens.end) != u64(part.tokens.start) + 1 {return result, .Invalid_Value}
					token, token_error := syntax.token(tree, part.tokens.start)
					if token_error != .None || token.span != part.span || token.kind != .Kw_Using {
						return result, .Invalid_Value
					}
					using_declaration = true
				} else if part.kind != .Name && part.kind != .Type_Region {
					return result, .Invalid_Value
				}
				child, child_error = syntax.next_sibling(tree, child)
				if child_error != .None {return result, .Invalid_Value}
			}
			if using_declaration {
				record_collection_uncovered(&result, item, node)
				item, item_error = syntax.next_sibling(tree, item)
				if item_error != .None {return result, .Invalid_Value}
				continue
			}
			child, child_error = syntax.first_child(tree, declaration)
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
					scope := file_scope if file_private else package_scope
					symbol_kind := kind
					if retain_attributes && kind == .Constant {
						procedure, procedure_error := retained_declaration_is_procedure(tree, value_region, value_index)
						if procedure_error != .None {return result, procedure_error}
						if procedure {symbol_kind = .Procedure}
					}
					symbol, symbol_error := artifact_symbol(artifact, name, scope, symbol_kind, 0, private, part.span)
					if symbol_error != .None {return result, symbol_error}
					declarations[result.count] = {symbol, view.file, declaration, value_index}
					result.count += 1
					value_index += 1
				}
				child, child_error = syntax.next_sibling(tree, child)
				if child_error != .None {return result, .Invalid_Value}
			}
		case:
			record_collection_uncovered(&result, item, node)
		}
		item, item_error = syntax.next_sibling(tree, item)
		if item_error != .None {return result, .Invalid_Value}
	}
	return result, .None
}
