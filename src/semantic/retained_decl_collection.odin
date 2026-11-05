package semantic

import "../syntax"

@(private="package", require_results)
retained_attributed_visibility :: proc(tree: syntax.Tree, list: syntax.Node_ID, text: string, reader: Text_Literal_Reader, builtin: ^bool = nil, only_builtin: ^bool = nil, only_variable: ^bool = nil, thread_local: ^Retained_Foreign_Thread_Local = nil, readonly: ^bool = nil) -> (private, file_private, supported: bool, error: Error) {
	list_node, list_error := syntax.node(tree, list)
	if list_error != .None || list_node.kind != .Attribute_List {return false, false, false, .Invalid_Value}
	group, group_error := syntax.first_child(tree, list)
	if group_error != .None {return false, false, false, .Invalid_Value}
	for group != 0 {
		group_node, node_error := syntax.node(tree, group)
		operator, operator_error := syntax.first_child(tree, group)
		if node_error != .None || group_node.kind != .Attribute_Group ||
		   operator_error != .None || operator == 0 {return false, false, false, .Invalid_Value}
		contents, contents_error := syntax.next_sibling(tree, operator)
		if contents_error != .None || contents == 0 {return false, false, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, contents)
		if next_error != .None || next != 0 {return false, false, false, .Invalid_Value}
		contents_node, contents_node_error := syntax.node(tree, contents)
		if contents_node_error != .None {return false, false, false, .Invalid_Value}
		single := contents_node.kind == .Name
		entry := contents
		if !single {
			if contents_node.kind != .Attribute_Argument_List {return false, false, false, .None}
			entry, contents_error = syntax.first_child(tree, contents)
			if contents_error != .None {return false, false, false, .Invalid_Value}
		}
		for entry != 0 {
			name := entry
			argument := syntax.Node_ID(0)
			if !single {
				entry_node, entry_error := syntax.node(tree, entry)
				if entry_error != .None || entry_node.kind != .Attribute_Entry {return false, false, false, .Invalid_Value}
				name, entry_error = syntax.first_child(tree, entry)
				if entry_error != .None || name == 0 {return false, false, false, .Invalid_Value}
				op, op_error := syntax.next_sibling(tree, name)
				if op_error != .None {return false, false, false, .Invalid_Value}
				if op != 0 {
					argument, entry_error = syntax.next_sibling(tree, op)
					if entry_error != .None || argument == 0 {return false, false, false, .Invalid_Value}
					next, entry_error = syntax.next_sibling(tree, argument)
					if entry_error != .None || next != 0 {return false, false, false, .Invalid_Value}
				}
			}
			name_node, name_error := syntax.node(tree, name)
			if name_error != .None || name_node.kind != .Name || name_node.span.end < name_node.span.start ||
			   name_node.span.end > u64(len(text)) {return false, false, false, .Invalid_Value}
			attribute_name := text[int(name_node.span.start):int(name_node.span.end)]
			if only_builtin != nil && attribute_name != "builtin" {only_builtin^ = false}
			if only_variable != nil && attribute_name != "private" &&
			   (thread_local == nil || attribute_name != "thread_local") &&
			   (readonly == nil || attribute_name != "rodata") {only_variable^ = false}
			if readonly != nil && attribute_name == "rodata" {
				if readonly^ || argument != 0 {return false, false, false, .Uncovered_Construct}
				readonly^ = true
			}
			if builtin != nil && attribute_name == "builtin" {
				if builtin^ || argument != 0 {return false, false, false, .Uncovered_Construct}
				builtin^ = true
			}
			if attribute_name == "private" {
				if private {return false, false, false, .None}
				private = true
				if argument != 0 {
					if reader.decode == nil {return false, false, false, .None}
					region, region_error := syntax.node(tree, argument)
					expression, expression_error := syntax.first_child(tree, argument)
					if region_error != .None || expression_error != .None || expression == 0 {
						return false, false, false, .Invalid_Value
					}
					expression_node, expression_node_error := syntax.node(tree, expression)
					next, next_error = syntax.next_sibling(tree, expression)
					if expression_node_error != .None || next_error != .None {return false, false, false, .Invalid_Value}
					if region.kind != .Value_Region || expression_node.kind != .Literal_Expression || next != 0 ||
					   u64(expression_node.tokens.end) != u64(expression_node.tokens.start) + 1 {
						return false, false, false, .None
					}
					token, token_error := syntax.token(tree, expression_node.tokens.start)
					if token_error != .None {return false, false, false, .Invalid_Value}
					buffer: [7]u8
					decoded, is_text, decode_error := reader.decode(reader.user_data, token, buffer[:])
					if decode_error == .Too_Small {return false, false, false, .None}
					if decode_error != .None {return false, false, false, decode_error}
					if !is_text || token.kind == .Rune {return false, false, false, .None}
					if decoded.has_errors || decoded.byte_count < 0 || decoded.byte_count > len(buffer) {
						return false, false, false, .Invalid_Value
					}
					value := string(buffer[:decoded.byte_count])
					if value != "file" && value != "package" {return false, false, false, .None}
					file_private = value == "file"
				}
			}
			if thread_local != nil && attribute_name == "thread_local" {
				if thread_local^ != .None {return false, false, false, .Uncovered_Construct}
				thread_local^ = .Default
				if argument != 0 {
					if reader.decode == nil {return false, false, false, .None}
					region, region_error := syntax.node(tree, argument)
					expression, expression_error := syntax.first_child(tree, argument)
					if region_error != .None || expression_error != .None || expression == 0 {return false, false, false, .Invalid_Value}
					next, next_error = syntax.next_sibling(tree, expression)
					if next_error != .None || next != 0 || region.kind != .Value_Region {return false, false, false, .Invalid_Value}
					_, expression_node, unparen_error := retained_builtin_unparen(tree, expression)
					if unparen_error != .None {return false, false, false, unparen_error}
					if expression_node.kind != .Literal_Expression ||
					   expression_node.tokens.end != expression_node.tokens.start + 1 {return false, false, false, .None}
					token, token_error := syntax.token(tree, expression_node.tokens.start)
					if token_error != .None {return false, false, false, .Invalid_Value}
					buffer: [13]u8
					decoded, is_text, decode_error := reader.decode(reader.user_data, token, buffer[:])
					if decode_error == .Too_Small {return false, false, false, .None}
					if decode_error != .None {return false, false, false, decode_error}
					if !is_text || token.kind == .Rune {return false, false, false, .None}
					if decoded.has_errors || decoded.byte_count < 0 || decoded.byte_count > len(buffer) {
						return false, false, false, .Invalid_Value
					}
					switch string(buffer[:decoded.byte_count]) {
					case "default": thread_local^ = .Default
					case "globaldynamic": thread_local^ = .Global_Dynamic
					case "localdynamic": thread_local^ = .Local_Dynamic
					case "initialexec": thread_local^ = .Initial_Exec
					case "localexec": thread_local^ = .Local_Exec
					case: return false, false, false, .None
					}
				}
			}
			if single {break}
			entry, contents_error = syntax.next_sibling(tree, entry)
			if contents_error != .None {return false, false, false, .Invalid_Value}
		}
		group, group_error = syntax.next_sibling(tree, group)
		if group_error != .None {return false, false, false, .Invalid_Value}
	}
	return private, file_private, true, .None
}

@(private="package", require_results)
retained_validate_collected_visibility :: proc(input: Retained_Check_Input, file_private: bool, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if input.scope == 0 || u64(input.scope) > u64(len(artifact.scopes)) ||
	   input.retention_owner == 0 || u64(input.retention_owner) > u64(len(artifact.symbols)) {
		return .Invalid_Value
	}
	scope := artifact.scopes[int(input.scope) - 1]
	if scope.kind != .File || scope.parent == 0 || u64(scope.parent) > u64(len(artifact.scopes)) {
		return .Invalid_Scope
	}
	symbol := artifact.symbols[int(input.retention_owner) - 1]
	expected_scope := input.scope if file_private else scope.parent
	if !symbol.private || symbol.scope != expected_scope {return retained_uncovered_node(input, report)}
	return .None
}

@(private="package", require_results)
retained_runtime_builtin_attribute :: proc(tree: syntax.Tree, declaration: syntax.Node_ID, text: string, reader: Text_Literal_Reader, only_builtin: ^bool = nil) -> (bool, Error) {
	if only_builtin != nil {only_builtin^ = true}
	node, error := syntax.node(tree, declaration)
	if error != .None {return false, .Invalid_Value}
	if node.kind != .Value_Declaration || node.parent == 0 {return false, .None}
	parent, parent_error := syntax.node(tree, node.parent)
	if parent_error != .None {return false, .Invalid_Value}
	if parent.kind != .Attributed_Declaration {return false, .None}
	list, list_error := syntax.first_child(tree, node.parent)
	if list_error != .None || list == 0 {return false, .Invalid_Value}
	found := false
	_, _, supported, attribute_error := retained_attributed_visibility(tree, list, text, reader, &found, only_builtin)
	if attribute_error != .None {return false, attribute_error}
	if !supported {return false, .Uncovered_Construct}
	return found, .None
}
