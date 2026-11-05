package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_type_diagnostic_package :: proc(input: Retained_Check_Input, type: Type_ID) -> (string, bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data, error := artifact_data(checker.artifact)
	if error != .None {return "", false, error}
	canonical, canonical_error := type_identity(checker.artifact, type)
	if canonical_error != .None {return "", false, canonical_error}
	info, info_error := type_info(checker.artifact, canonical)
	if info_error != .None {return "", false, info_error}
	if info.kind != .Distinct {return "", false, .None}
	definition: Symbol
	found := false
	for symbol in data.symbols {
		if symbol.kind == .Type_Name && symbol.type == canonical && !symbol.alias {
			definition, found = symbol, true
			break
		}
	}
	if !found || definition.span.file == 0 {return "", false, .None}
	scope := definition.scope
	for scope != 0 {
		if u64(scope) > u64(len(data.scopes)) {return "", false, .Invalid_Scope}
		if data.scopes[int(scope) - 1].kind == .Package {break}
		scope = data.scopes[int(scope) - 1].parent
	}
	if scope == 0 {return "", false, .None}
	file_index := -1
	for file, i in input.declaration_files {
		if file.file != definition.span.file {continue}
		if file_index >= 0 {return "", false, .Invalid_Value}
		file_index = i
	}
	if file_index < 0 {return "", false, .None}
	file := input.declaration_files[file_index]
	if file.scope == 0 || u64(file.scope) > u64(len(data.scopes)) {return "", false, .Invalid_Scope}
	file_scope := data.scopes[int(file.scope) - 1]
	if file_scope.kind != .File || file_scope.parent != scope {return "", false, .None}
	view, view_error := source.view(file.snapshot)
	if view_error != .None || view.file != file.file ||
	   source.validate_span(file.snapshot, definition.span) != .None {return "", false, .Invalid_Value}
	child, child_error := syntax.first_child(file.tree, 1)
	if child_error != .None {return "", false, .Invalid_Value}
	package_name := ""
	for child != 0 {
		node, node_error := syntax.node(file.tree, child)
		if node_error != .None {return "", false, .Invalid_Value}
		if node.kind == .Package_Clause {
			name, name_error := syntax.first_child(file.tree, child)
			if name_error != .None || name == 0 || package_name != "" {return "", false, .Invalid_Value}
			name_node, name_node_error := syntax.node(file.tree, name)
			if name_node_error != .None || name_node.kind != .Name ||
			   source.validate_span(file.snapshot, name_node.span) != .None ||
			   name_node.span.end <= name_node.span.start {return "", false, .Invalid_Value}
			package_name = view.text[int(name_node.span.start):int(name_node.span.end)]
		}
		child, child_error = syntax.next_sibling(file.tree, child)
		if child_error != .None {return "", false, .Invalid_Value}
	}
	return package_name, package_name != "", .None
}
