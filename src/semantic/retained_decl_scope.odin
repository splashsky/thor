package semantic

import "../source"
import "../syntax"

@(private="package")
Retained_Package_Binding_Check :: struct {
	input: Retained_Check_Input,
	artifact: ^Artifact_Data,
	package_scope: Scope_ID,
	seen: []bool,
}

@(private="package", require_results)
retained_scope_mark_name :: proc(state: ^Retained_Package_Binding_Check, file: Retained_Declaration_File, scope: Scope_ID, span: source.Span, spelling: string, match_name, private: bool) -> (bool, Error) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None || span.file != view.file || span.end < span.start ||
	   span.end > u64(len(view.text)) {return false, .Invalid_Value}
	found := -1
	for symbol, index in state.artifact.symbols {
		if symbol.scope != scope || symbol.span != span || symbol.private != private {continue}
		if match_name && member_name(state.artifact, symbol) != spelling {continue}
		if found >= 0 {return false, .None}
		found = index
	}
	if found < 0 || state.seen[found] {return false, .None}
	state.seen[found] = true
	return true, .None
}

@(private="package", require_results)
retained_scope_mark_import :: proc(state: ^Retained_Package_Binding_Check, file: Retained_Declaration_File, item: syntax.Node_ID) -> (bool, Error) {
	view, view_error := source.view(file.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	part, part_error := syntax.first_child(file.tree, item)
	if part_error != .None {return false, .Invalid_Value}
	alias, path: source.Span
	for part != 0 {
		node, node_error := syntax.node(file.tree, part)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Name {
			if alias.file != 0 {return false, .None}
			alias = node.span
		} else if node.kind == .Value_Region {
			if path.file != 0 {return false, .None}
			path = node.span
		}
		part, part_error = syntax.next_sibling(file.tree, part)
		if part_error != .None {return false, .Invalid_Value}
	}
	if path.file == 0 {return false, .None}
	span := alias if alias.file != 0 else path
	if span.end < span.start || span.end > u64(len(view.text)) {return false, .Invalid_Value}
	name := view.text[int(span.start):int(span.end)] if alias.file != 0 else ""
	marked, error := retained_scope_mark_name(state, file, file.scope, span, name, alias.file != 0, false)
	if error != .None || !marked {return false, error}
	data := (^Retained_Checker_Data)(state.input.checker)
	for imported in data.imports {
		symbol := state.artifact.symbols[int(imported.symbol) - 1]
		if symbol.scope == file.scope && symbol.span == span && symbol.kind == .Import_Name &&
		   imported.target != 0 && u64(imported.target) <= u64(len(state.artifact.scopes)) &&
		   state.artifact.scopes[int(imported.target) - 1].kind == .Package {
			return true, .None
		}
	}
	return false, .None
}
