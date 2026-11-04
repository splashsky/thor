package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_foreign_import :: proc(tree: syntax.Tree, item: syntax.Node_ID, text: string) -> (syntax.Node_ID, source.Span, bool, bool, Error) {
	node, error := syntax.node(tree, item)
	if error != .None {return 0, {}, false, false, .Invalid_Value}
	declaration := item
	list := syntax.Node_ID(0)
	if node.kind == .Attributed_Declaration {
		list, error = syntax.first_child(tree, item)
		if error != .None || list == 0 {return 0, {}, false, false, .Invalid_Value}
		declaration, error = syntax.next_sibling(tree, list)
		if error != .None || declaration == 0 {return 0, {}, false, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		if next_error != .None || next != 0 {return 0, {}, false, false, .Invalid_Value}
		node, error = syntax.node(tree, declaration)
		if error != .None {return 0, {}, false, false, .Invalid_Value}
	}
	if node.kind == .Region {
		declaration, error = syntax.first_child(tree, declaration)
		if error != .None || declaration == 0 {return 0, {}, false, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		if next_error != .None || next != 0 {return 0, {}, false, false, .Invalid_Value}
		node, error = syntax.node(tree, declaration)
		if error != .None {return 0, {}, false, false, .Invalid_Value}
	}
	if node.kind != .Foreign_Import_Declaration {return 0, {}, false, false, .None}
	child, child_error := syntax.first_child(tree, declaration)
	if child_error != .None {return 0, {}, false, false, .Invalid_Value}
	name := source.Span{}
	for child != 0 {
		part, part_error := syntax.node(tree, child)
		if part_error != .None {return 0, {}, false, false, .Invalid_Value}
		if part.kind == .Name {
			if name.file != 0 {return 0, {}, false, false, .Invalid_Value}
			name = part.span
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return 0, {}, false, false, .Invalid_Value}
	}
	if name.file == 0 {return 0, {}, false, false, .None}
	if name.end <= name.start || name.end > u64(len(text)) {return 0, {}, false, false, .Invalid_Value}
	exported := false
	if list != 0 {
		list_node, list_error := syntax.node(tree, list)
		if list_error != .None || list_node.kind != .Attribute_List {return 0, {}, false, false, .Invalid_Value}
		group, group_error := syntax.first_child(tree, list)
		if group_error != .None {return 0, {}, false, false, .Invalid_Value}
		for group != 0 {
			group_node, group_node_error := syntax.node(tree, group)
			operator, operator_error := syntax.first_child(tree, group)
			if group_node_error != .None || group_node.kind != .Attribute_Group ||
			   operator_error != .None || operator == 0 {return 0, {}, false, false, .Invalid_Value}
			contents, contents_error := syntax.next_sibling(tree, operator)
			if contents_error != .None || contents == 0 {return 0, {}, false, false, .Invalid_Value}
			contents_node, contents_node_error := syntax.node(tree, contents)
			if contents_node_error != .None {return 0, {}, false, false, .Invalid_Value}
			single := contents_node.kind == .Name
			entry := contents
			if !single {
				if contents_node.kind != .Attribute_Argument_List {return 0, {}, false, false, .Invalid_Value}
				entry, contents_error = syntax.first_child(tree, contents)
				if contents_error != .None {return 0, {}, false, false, .Invalid_Value}
			}
			for entry != 0 {
				attribute := entry
				if !single {
					entry_node, entry_error := syntax.node(tree, entry)
					if entry_error != .None || entry_node.kind != .Attribute_Entry {return 0, {}, false, false, .Invalid_Value}
					attribute, entry_error = syntax.first_child(tree, entry)
					if entry_error != .None || attribute == 0 {return 0, {}, false, false, .Invalid_Value}
				}
				attribute_node, attribute_error := syntax.node(tree, attribute)
				if attribute_error != .None || attribute_node.kind != .Name ||
				   attribute_node.span.end < attribute_node.span.start || attribute_node.span.end > u64(len(text)) {
					return 0, {}, false, false, .Invalid_Value
				}
				if text[int(attribute_node.span.start):int(attribute_node.span.end)] == "export" {exported = true}
				if single {break}
				entry, contents_error = syntax.next_sibling(tree, entry)
				if contents_error != .None {return 0, {}, false, false, .Invalid_Value}
			}
			group, group_error = syntax.next_sibling(tree, group)
			if group_error != .None {return 0, {}, false, false, .Invalid_Value}
		}
	}
	return declaration, name, exported, true, .None
}

@(private="package", require_results)
retained_foreign_block :: proc(tree: syntax.Tree, item: syntax.Node_ID) -> (syntax.Node_ID, bool, Error) {
	node, error := syntax.node(tree, item)
	if error != .None {return 0, false, .Invalid_Value}
	declaration := item
	if node.kind == .Attributed_Declaration {
		list, list_error := syntax.first_child(tree, item)
		if list_error != .None || list == 0 {return 0, false, .Invalid_Value}
		declaration, error = syntax.next_sibling(tree, list)
		if error != .None || declaration == 0 {return 0, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		node, error = syntax.node(tree, declaration)
		if next_error != .None || next != 0 || error != .None {return 0, false, .Invalid_Value}
	}
	if node.kind == .Region {
		declaration, error = syntax.first_child(tree, declaration)
		if error != .None || declaration == 0 {return 0, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		node, error = syntax.node(tree, declaration)
		if error != .None || next_error != .None || next != 0 {return 0, false, .Invalid_Value}
	}
	if node.kind != .Foreign_Block_Declaration {return 0, false, .None}
	operator, operator_error := syntax.first_child(tree, declaration)
	if operator_error != .None || operator == 0 {return 0, false, .Invalid_Value}
	part, part_error := syntax.next_sibling(tree, operator)
	if part_error != .None || part == 0 {return 0, false, .Invalid_Value}
	part_node, part_node_error := syntax.node(tree, part)
	if part_node_error != .None {return 0, false, .Invalid_Value}
	if part_node.kind == .Name {
		part, part_error = syntax.next_sibling(tree, part)
		if part_error != .None || part == 0 {return 0, false, .Invalid_Value}
		part_node, part_node_error = syntax.node(tree, part)
		if part_node_error != .None {return 0, false, .Invalid_Value}
	}
	next, next_error := syntax.next_sibling(tree, part)
	if next_error != .None || next != 0 || part_node.kind != .Foreign_Body_Region {
		return 0, false, .Invalid_Value
	}
	block, block_error := syntax.first_child(tree, part)
	if block_error != .None || block == 0 {return 0, false, .Invalid_Value}
	next, next_error = syntax.next_sibling(tree, block)
	block_node, block_node_error := syntax.node(tree, block)
	if next_error != .None || next != 0 || block_node_error != .None ||
	   block_node.kind != .Foreign_Declaration_Block {return 0, false, .Invalid_Value}
	return block, true, .None
}

@(private="package", require_results)
retained_foreign_value :: proc(tree: syntax.Tree, declaration: syntax.Node_ID) -> (syntax.Node_ID, Symbol_Kind, int, bool, Error) {
	node, error := syntax.node(tree, declaration)
	if error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
	if node.kind != .Foreign_Value_Declaration {return 0, .Invalid, 0, false, .None}
	names, names_error := syntax.first_child(tree, declaration)
	if names_error != .None || names == 0 {return 0, .Invalid, 0, false, .Invalid_Value}
	names_node, names_node_error := syntax.node(tree, names)
	if names_node_error != .None || names_node.kind != .Name_List {return 0, .Invalid, 0, false, .Invalid_Value}
	name, name_error := syntax.first_child(tree, names)
	if name_error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
	count := 0
	for name != 0 {
		name_node, name_node_error := syntax.node(tree, name)
		if name_node_error != .None || name_node.kind != .Name {return 0, .Invalid, 0, false, .Invalid_Value}
		count += 1
		name, name_error = syntax.next_sibling(tree, name)
		if name_error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
	}
	if count == 0 {return 0, .Invalid, 0, false, .Invalid_Value}
	colon, colon_error := syntax.next_sibling(tree, names)
	if colon_error != .None || colon == 0 {return 0, .Invalid, 0, false, .Invalid_Value}
	colon_node, colon_node_error := syntax.node(tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator || colon_node.tokens.end != colon_node.tokens.start + 1 {
		return 0, .Invalid, 0, false, .Invalid_Value
	}
	colon_token, colon_token_error := syntax.token(tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon {return 0, .Invalid, 0, false, .Invalid_Value}
	part, part_error := syntax.next_sibling(tree, colon)
	if part_error != .None || part == 0 {return 0, .Invalid, 0, false, .Invalid_Value}
	part_node, part_node_error := syntax.node(tree, part)
	if part_node_error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
	if part_node.kind != .Operator {
		part, part_error = syntax.next_sibling(tree, part)
		if part_error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
		if part == 0 {return names, .Variable, count, true, .None}
		part_node, part_node_error = syntax.node(tree, part)
		if part_node_error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
	}
	if part_node.kind != .Operator || part_node.tokens.end != part_node.tokens.start + 1 {
		return 0, .Invalid, 0, false, .None
	}
	token, token_error := syntax.token(tree, part_node.tokens.start)
	values, values_error := syntax.next_sibling(tree, part)
	if token_error != .None || values_error != .None || values == 0 {return 0, .Invalid, 0, false, .Invalid_Value}
	values_node, values_node_error := syntax.node(tree, values)
	next, next_error := syntax.next_sibling(tree, values)
	if values_node_error != .None || values_node.kind != .Expression_List || next_error != .None || next != 0 {
		return 0, .Invalid, 0, false, .Invalid_Value
	}
	if token.kind == .Assign {return names, .Variable, count, true, .None}
	if token.kind != .Colon {return 0, .Invalid, 0, false, .None}
	value, value_error := syntax.first_child(tree, values)
	if value_error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
	value_count := 0
	for value != 0 {
		procedure, procedure_error := retained_expression_is_procedure(tree, value)
		if procedure_error != .None {return 0, .Invalid, 0, false, procedure_error}
		if !procedure {return 0, .Invalid, 0, false, .None}
		value_count += 1
		value, value_error = syntax.next_sibling(tree, value)
		if value_error != .None {return 0, .Invalid, 0, false, .Invalid_Value}
	}
	if value_count != count {return 0, .Invalid, 0, false, .None}
	return names, .Procedure, count, true, .None
}

@(private="package", require_results)
retained_collect_foreign_block :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, tree: syntax.Tree, text: string, reader: Text_Literal_Reader, file: source.File_ID, block: syntax.Node_ID, block_private, block_file_private, default_private, default_file_private: bool, output: []Collected_Declaration, report: ^Collection_Result) -> (int, bool, Error) {
	count := 0
	complete := true
	for pass in 0..<2 {
		item, item_error := syntax.first_child(tree, block)
		if item_error != .None {return count, false, .Invalid_Value}
		index := 0
		for item != 0 {
			declaration := item
			private, file_private := block_private, block_file_private
			item_node, item_node_error := syntax.node(tree, item)
			if item_node_error != .None {return count, false, .Invalid_Value}
			if item_node.kind == .Attributed_Declaration {
				list, list_error := syntax.first_child(tree, item)
				if list_error != .None || list == 0 {return count, false, .Invalid_Value}
				candidate, candidate_error := syntax.next_sibling(tree, list)
				if candidate_error != .None || candidate == 0 {return count, false, .Invalid_Value}
				next, next_error := syntax.next_sibling(tree, candidate)
				if next_error != .None || next != 0 {return count, false, .Invalid_Value}
				local_private, local_file_private, supported, visibility_error := retained_attributed_visibility(tree, list, text, reader)
				if visibility_error != .None {return count, false, visibility_error}
				if supported {
					declaration = candidate
					private = private || local_private
					file_private = file_private || local_file_private
				}
			}
			names, kind, name_count, supported, error := retained_foreign_value(tree, declaration)
			if error != .None {return count, false, error}
			if !supported {
				complete = false
				if pass == 1 {record_collection_uncovered(report, item, item_node)}
				item, item_error = syntax.next_sibling(tree, item)
				if item_error != .None {return count, false, .Invalid_Value}
				continue
			}
			if !private {
				private, file_private = default_private, default_file_private
			}
			name, name_error := syntax.first_child(tree, names)
			if name_error != .None {return count, false, .Invalid_Value}
			for ordinal := 0; name != 0; ordinal += 1 {
				part, part_error := syntax.node(tree, name)
				if part_error != .None || part.span.file != file || part.span.end <= part.span.start ||
				   part.span.end > u64(len(text)) {return count, false, .Invalid_Value}
				if pass == 1 {
					spelling := text[int(part.span.start):int(part.span.end)]
					scope := file_scope if file_private else package_scope
					symbol, symbol_error := artifact_symbol(artifact, spelling, scope, kind, 0, private, part.span)
					if symbol_error != .None {return count, false, symbol_error}
					output[index] = {symbol, file, declaration, ordinal}
					count += 1
				}
				if index == max(int) {return count, false, .Too_Large}
				index += 1
				name, name_error = syntax.next_sibling(tree, name)
				if name_error != .None {return count, false, .Invalid_Value}
			}
			if name_count == 0 {return count, false, .Invalid_Value}
			item, item_error = syntax.next_sibling(tree, item)
			if item_error != .None {return count, false, .Invalid_Value}
		}
		if pass == 0 && index > len(output) {return 0, false, .Exhausted}
	}
	return count, complete, .None
}
