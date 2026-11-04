package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Import :: struct {
	symbol: Symbol_ID,
	target: Scope_ID,
	required_by_attribute: bool,
}

@(require_results)
collect_retained_import :: proc(checker: Retained_Checker, file_scope, target_scope: Scope_ID, name: string, span: source.Span) -> (Symbol_ID, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if file_scope == 0 || u64(file_scope) > u64(len(artifact.scopes)) ||
	   target_scope == 0 || u64(target_scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(file_scope) - 1].kind != .File ||
	   artifact.scopes[int(target_scope) - 1].kind != .Package {
		return 0, .Invalid_Scope
	}
	if name == "" || span.file == 0 || span.end < span.start {return 0, .Invalid_Value}
	if u64(len(data.imports)) >= u64(max(u32)) {return 0, .Too_Large}
	if reserve(&data.imports, len(data.imports) + 1) != nil {return 0, .Allocation_Failed}
	symbol, symbol_error := artifact_symbol(data.artifact, name, file_scope, .Import_Name, 0, false, span)
	if symbol_error != .None {return 0, symbol_error}
	append(&data.imports, Retained_Import{symbol = symbol, target = target_scope})
	return symbol, .None
}

@(private="package", require_results)
retained_import_attributes :: proc(tree: syntax.Tree, declaration: syntax.Node_ID, snapshot: source.Snapshot) -> (required, supported: bool, error: Error) {
	node, node_error := syntax.node(tree, declaration)
	view, view_error := source.view(snapshot)
	if node_error != .None || view_error != .None || node.kind != .Import_Declaration ||
	   node.span.file != view.file {return false, false, .Invalid_Value}
	parent, parent_error := syntax.node(tree, node.parent)
	if parent_error != .None {return false, false, .Invalid_Value}
	if parent.kind == .File {return false, true, .None}
	if parent.kind != .Attributed_Declaration || parent.parent != 1 {return false, false, .None}
	list, list_error := syntax.first_child(tree, node.parent)
	if list_error != .None || list == 0 {return false, false, .Invalid_Value}
	list_node, list_node_error := syntax.node(tree, list)
	inner, inner_error := syntax.next_sibling(tree, list)
	if list_node_error != .None || list_node.kind != .Attribute_List ||
	   inner_error != .None || inner != declaration {return false, false, .Invalid_Value}
	next, next_error := syntax.next_sibling(tree, inner)
	if next_error != .None || next != 0 {return false, false, .Invalid_Value}
	group, group_error := syntax.first_child(tree, list)
	if group_error != .None || group == 0 {return false, false, .Invalid_Value}
	for group != 0 {
		group_node, group_node_error := syntax.node(tree, group)
		operator, operator_error := syntax.first_child(tree, group)
		if group_node_error != .None || group_node.kind != .Attribute_Group ||
		   operator_error != .None || operator == 0 {return false, false, .Invalid_Value}
		contents, contents_error := syntax.next_sibling(tree, operator)
		if contents_error != .None || contents == 0 {return false, false, .Invalid_Value}
		next, next_error = syntax.next_sibling(tree, contents)
		contents_node, contents_node_error := syntax.node(tree, contents)
		if next_error != .None || next != 0 || contents_node_error != .None {return false, false, .Invalid_Value}
		single := contents_node.kind == .Name
		entry := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return false, false, .Invalid_Value}
			entry, contents_error = syntax.first_child(tree, contents)
			if contents_error != .None || entry == 0 {return false, false, .Invalid_Value}
		}
		for entry != 0 {
			entry_node, entry_error := syntax.node(tree, entry)
			if entry_error != .None {return false, false, .Invalid_Value}
			name := entry
			if !single {
				if entry_node.kind != .Attribute_Entry {return false, false, .Invalid_Value}
				name, entry_error = syntax.first_child(tree, entry)
				if entry_error != .None || name == 0 {return false, false, .Invalid_Value}
				argument, argument_error := syntax.next_sibling(tree, name)
				if argument_error != .None {return false, false, .Invalid_Value}
				if argument != 0 {return false, false, .None}
			}
			name_node, name_error := syntax.node(tree, name)
			if name_error != .None || name_node.kind != .Name || name_node.span.file != view.file ||
			   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
				return false, false, .Invalid_Value
			}
			if view.text[int(name_node.span.start):int(name_node.span.end)] != "require" || required {
				return false, false, .None
			}
			required = true
			if single {break}
			entry, entry_error = syntax.next_sibling(tree, entry)
			if entry_error != .None {return false, false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(tree, group)
		if group_error != .None {return false, false, .Invalid_Value}
	}
	return required, true, .None
}


@(require_results)
retained_import_target :: proc "contextless" (checker: Retained_Checker, symbol: Symbol_ID) -> (Scope_ID, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) ||
	   artifact.symbols[int(symbol) - 1].kind != .Import_Name {
		return 0, .Invalid_Symbol
	}
	for imported in data.imports {
		if imported.symbol == symbol {return imported.target, .None}
	}
	return 0, .Unresolved
}
