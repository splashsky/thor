package semantic

import "../source"
import "../syntax"

@(private="package", require_results)
retained_typeid_bind_package_declaration :: proc(input: Retained_Check_Input, type: Type_ID, symbol: Symbol_ID) -> (bool, Error) {
	bytes := make([dynamic]u8, 0, 0, input.scratch)
	defer delete(bytes)
	found, name_error := retained_typeid_write_package_declaration(input, symbol, &bytes)
	if name_error != .None || !found {return false, name_error}
	checker := (^Retained_Checker_Data)(input.checker)
	if error := retained_typeid_bind_name(checker.artifact, type, string(bytes[:])); error != .None {
		return false, error
	}
	return true, .None
}

@(private="package", require_results)
retained_typeid_write_package_declaration :: proc(input: Retained_Check_Input, symbol: Symbol_ID, bytes: ^[dynamic]u8) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data, artifact_error := artifact_writable(checker.artifact)
	if artifact_error != .None {return false, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {return false, .Invalid_Symbol}
	if input.scope == 0 || u64(input.scope) > u64(len(data.scopes)) {return false, .Invalid_Scope}
	scope := data.scopes[int(input.scope) - 1]
	declaration := data.symbols[int(symbol) - 1]
	if scope.kind != .File || scope.parent == 0 || u64(scope.parent) > u64(len(data.scopes)) ||
	   data.scopes[int(scope.parent) - 1].kind != .Package ||
	   declaration.scope != scope.parent && declaration.scope != input.scope {
		return false, .None
	}
	private := declaration.private || declaration.scope == input.scope
	filename := ""
	if private {
		if !input.typeid_source_paths_proven {return false, .None}
		for file in input.source_location_files {
			if file.file != declaration.span.file {continue}
			if filename != "" || file.path == "" {return false, .Invalid_Value}
			filename = file.path
		}
		if filename == "" {return false, .None}
		start := 0
		for char, index in filename {
			if char == '/' || char == '\\' {start = index + 1}
		}
		filename = filename[start:]
		if filename == "" {return false, .Invalid_Value}
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	if declaration.span.file != view.file {return false, .Invalid_Value}
	child, child_error := syntax.first_child(input.tree, 1)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(input.tree, child)
		if node_error != .None {return false, .Invalid_Value}
		if node.kind == .Package_Clause {
			name, name_error := syntax.first_child(input.tree, child)
			if name_error != .None || name == 0 {return false, .Invalid_Value}
			name_node, name_node_error := syntax.node(input.tree, name)
			if name_node_error != .None || name_node.kind != .Name ||
			   name_node.span.end <= name_node.span.start || name_node.span.end > u64(len(view.text)) {
				return false, .Invalid_Value
			}
			package_name := view.text[int(name_node.span.start):int(name_node.span.end)]
			entity_name := member_name(data, declaration)
			if entity_name == "" || entity_name == "_" {return false, .Invalid_Value}
			if error := retained_typeid_append(bytes, package_name); error != .None {return false, error}
			if private && package_name == "llvm" {
				if error := retained_typeid_append(bytes, "$"); error != .None {return false, error}
			}
			if error := retained_typeid_append(bytes, "::"); error != .None {return false, error}
			if private {
				if error := retained_typeid_append(bytes, "["); error != .None {return false, error}
				if error := retained_typeid_append(bytes, filename); error != .None {return false, error}
				if error := retained_typeid_append(bytes, "]::"); error != .None {return false, error}
			}
			if error := retained_typeid_append(bytes, entity_name); error != .None {return false, error}
			return true, .None
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	return false, .None
}

@(private="package", require_results)
retained_typeid_bind_generic_record :: proc(record: Retained_Generic_Record, instance: Type_ID, args: []Retained_Operand) -> (bool, Error) {
	input := record.input
	checker := (^Retained_Checker_Data)(input.checker)
	data, artifact_error := artifact_data(checker.artifact)
	if artifact_error != .None {return false, artifact_error}
	if len(args) != len(record.parameters) {return false, .Invalid_Value}
	bytes := make([dynamic]u8, 0, 0, input.scratch)
	defer delete(bytes)
	found, name_error := retained_typeid_write_package_declaration(input, record.owner, &bytes)
	if name_error != .None || !found {return false, name_error}
	if error := retained_typeid_append(&bytes, "("); error != .None {return false, error}
	for parameter, i in record.parameters {
		if i != 0 {
			if error := retained_typeid_append(&bytes, ","); error != .None {return false, error}
		}
		if error := retained_typeid_append(&bytes, parameter.name); error != .None {return false, error}
		if error := retained_typeid_append(&bytes, ":"); error != .None {return false, error}
		argument := args[i]
		if argument.mode == .Type {
			if parameter.type != 0 {return false, .Invalid_Value}
			path: [65]Type_ID
			if !retained_type_proven(data, argument.type, &path, 0) {return false, .None}
			if error := retained_typeid_append(&bytes, "$"); error != .None {return false, error}
			write_error := retained_typeid_write(data, argument.type, &bytes, 0)
			if write_error == .Uncovered_Construct {return false, .None}
			if write_error != .None {return false, write_error}
		} else if argument.mode == .Constant {
			if parameter.type == 0 || argument.exact == 0 || u64(argument.exact) > u64(len(checker.values)) {
				return false, .Invalid_Value
			}
			value := checker.values[int(argument.exact) - 1].value
			if value.kind != .Integer || value.components[0].kind != .Integer {return false, .None}
			if error := retained_typeid_append(&bytes, "$$"); error != .None {return false, error}
			if error := retained_typeid_append(&bytes, value.components[0].text); error != .None {return false, error}
		} else {
			return false, .Invalid_Value
		}
	}
	if error := retained_typeid_append(&bytes, ")"); error != .None {return false, error}
	if error := retained_typeid_bind_name(checker.artifact, instance, string(bytes[:])); error != .None {
		return false, error
	}
	return true, .None
}
