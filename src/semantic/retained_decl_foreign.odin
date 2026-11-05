package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_foreign_import_source_extension :: proc(path: string) -> bool {
	start := 0
	for c, i in path {
		if c == '/' || c == '\\' {start = i + 1}
	}
	dot := -1
	for i := start; i < len(path); i += 1 {
		if path[i] == '.' {dot = i}
	}
	if dot < 0 {return false}
	extension := path[dot:]
	for prohibited in ([?]string{".c", ".cpp", ".cxx", ".h", ".hpp", ".hxx"}) {
		if len(extension) != len(prohibited) {continue}
		matches := true
		for i in 0..<len(extension) {
			c := extension[i]
			if c >= 'A' && c <= 'Z' {c += 'a' - 'A'}
			if c != prohibited[i] {matches = false; break}
		}
		if matches {return true}
	}
	return false
}

@(require_results)
retained_check_foreign_import_values :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (bool, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return false, error}
	if node.kind != .Foreign_Import_Declaration {return false, .Invalid_Value}
	list := syntax.Node_ID(0)
	child, child_error := syntax.first_child(input.tree, input.node)
	if child_error != .None {return false, .Invalid_Value}
	for child != 0 {
		part, part_error := syntax.node(input.tree, child)
		if part_error != .None {return false, .Invalid_Value}
		if part.kind == .Foreign_Path_List {
			if list != 0 {return false, .Invalid_Value}
			list = child
		}
		child, child_error = syntax.next_sibling(input.tree, child)
		if child_error != .None {return false, .Invalid_Value}
	}
	if list == 0 {return false, .Invalid_Value}
	list_node, list_error := syntax.node(input.tree, list)
	if list_error != .None {return false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, list_node.tokens.start)
	if token_error != .None {return false, .Invalid_Value}
	if token.kind != .Open_Brace && token.kind != .String && token.kind != .Raw_String {
		return false, retained_uncovered_node(input, report)
	}
	expression, expression_error := syntax.first_child(input.tree, list)
	if expression_error != .None {return false, .Invalid_Value}
	if expression == 0 {return false, retained_uncovered_node(input, report)}
	sink := input.diagnostics
	message_count, label_count, note_count, text_count := 0, 0, 0, 0
	if sink != nil {
		message_count, label_count, note_count, text_count = sink.message_count, sink.label_count, sink.note_count, sink.text_count
	}
	completed := false
	defer if !completed && sink != nil {
		sink.message_count, sink.label_count, sink.note_count, sink.text_count = message_count, label_count, note_count, text_count
	}
	data := (^Retained_Checker_Data)(input.checker)
	valid := true
	for expression != 0 {
		expression_node, node_error := syntax.node(input.tree, expression)
		if node_error != .None {return false, .Invalid_Value}
		nested := input
		nested.node, nested.expected_type = expression, 0
		before := 0
		if sink != nil {before = sink.message_count}
		operand, check_error := check_retained_expression(nested, report)
		if check_error != .None {return false, check_error}
		if sink != nil && sink.message_count != before {return false, retained_uncovered_node(input, report)}
		if (operand.mode == .Variable || operand.mode == .Value) && operand.exact == 0 {
			if sink == nil || expression_node.span.end < expression_node.span.start ||
			   expression_node.span.end - expression_node.span.start > u64(max(int)) {
				return false, retained_uncovered_node(nested, report)
			}
			size := int(expression_node.span.end - expression_node.span.start)
			spelling_buffer := make([]u8, size, input.scratch)
			if len(spelling_buffer) != size {return false, .Allocation_Failed}
			spelling, spelling_error := retained_simple_expression_text(input, expression, spelling_buffer)
			if spelling_error != .None {
				delete(spelling_buffer, input.scratch)
				if spelling_error == .Invalid_Kind || spelling_error == .Too_Small {
					return false, retained_uncovered_node(nested, report)
				}
				return false, spelling_error
			}
			prefix := "Expected a constant string value, got '"
			if len(spelling) > max(int) - len(prefix) - 1 {
				delete(spelling_buffer, input.scratch)
				return false, .Too_Large
			}
			message := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
			if message == nil {
				delete(spelling_buffer, input.scratch)
				return false, .Allocation_Failed
			}
			at := copy(message, prefix)
			at += copy(message[at:], spelling)
			at += copy(message[at:], "'")
			diagnostic_error := retained_record_diagnostic(sink, diagnostic.Message{
				code = "SEM064", severity = .Error, primary = expression_node.span, message = string(message[:at]),
			})
			delete(message, input.scratch)
			delete(spelling_buffer, input.scratch)
			if diagnostic_error != .None {return false, diagnostic_error}
			valid = false
			expression, expression_error = syntax.next_sibling(input.tree, expression)
			if expression_error != .None {return false, .Invalid_Value}
			continue
		}
		if operand.mode != .Constant || operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {
			return false, retained_uncovered_node(input, report)
		}
		value_kind := data.values[int(operand.exact) - 1].value.kind
		if value_kind != .String && value_kind != .String16 {
			if sink == nil {return false, retained_uncovered_node(input, report)}
			arena: mem.Dynamic_Arena
			mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
			defer mem.dynamic_arena_destroy(&arena)
			type_name, rendered := render_member_type(data.artifact, operand.type, input.description, mem.dynamic_arena_allocator(&arena))
			if !rendered {return false, retained_uncovered_node(input, report)}
			prefix := "Expected a constant string value, got value of type '"
			if len(type_name) > max(int) - len(prefix) - 1 {return false, .Too_Large}
			buffer := make([]u8, len(prefix) + len(type_name) + 1, input.scratch)
			if buffer == nil {return false, .Allocation_Failed}
			at := copy(buffer, prefix)
			at += copy(buffer[at:], type_name)
			at += copy(buffer[at:], "'")
			diagnostic_error := retained_record_diagnostic(sink, diagnostic.Message{
				code = "SEM064", severity = .Error, primary = expression_node.span, message = string(buffer[:at]),
			})
			delete(buffer, input.scratch)
			if diagnostic_error != .None {return false, diagnostic_error}
			valid = false
		}
		expression, expression_error = syntax.next_sibling(input.tree, expression)
		if expression_error != .None {return false, .Invalid_Value}
	}
	completed = true
	return valid, .None
}

@(private="package", require_results)
retained_foreign_path_name :: proc(path: string) -> (string, bool) {
	start, end := 0, len(path)
	for c, i in path {
		if c == '/' || c == '\\' {start = i + 1}
	}
	for i := end - 1; i >= start; i -= 1 {
		if path[i] == '.' {
			if i > start {end = i}
			break
		}
	}
	if start >= end {return "", false}
	name := path[start:end]
	if name == "_" {return "", false}
	for c, i in name {
		if !((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' ||
		     (i != 0 && c >= '0' && c <= '9')) {return "", false}
	}
	return name, true
}

@(private="package", require_results)
retained_implicit_foreign_name :: proc(tree: syntax.Tree, declaration: syntax.Node_ID, file: source.File_ID, paths: []Retained_Foreign_Import_Path) -> (source.Span, string, bool, Error) {
	operator, operator_error := syntax.first_child(tree, declaration)
	if operator_error != .None || operator == 0 {return {}, "", false, .Invalid_Value}
	operator_node, node_error := syntax.node(tree, operator)
	if node_error != .None || operator_node.kind != .Operator {return {}, "", false, .Invalid_Value}
	part := operator
	list := syntax.Node_ID(0)
	for part != 0 {
		node, error := syntax.node(tree, part)
		if error != .None {return {}, "", false, .Invalid_Value}
		if node.kind == .Foreign_Path_List {
			if list != 0 {return {}, "", false, .Invalid_Value}
			list = part
		}
		part, error = syntax.next_sibling(tree, part)
		if error != .None {return {}, "", false, .Invalid_Value}
	}
	if list == 0 {return {}, "", false, .Invalid_Value}
	list_node, list_error := syntax.node(tree, list)
	if list_error != .None {return {}, "", false, .Invalid_Value}
	token, token_error := syntax.token(tree, list_node.tokens.start)
	if token_error != .None {return {}, "", false, .Invalid_Value}
	if token.kind == .Open_Brace {return {}, "", false, .None}
	expression, expression_error := syntax.first_child(tree, list)
	if expression_error != .None || expression == 0 {return {}, "", false, .Invalid_Value}
	next, next_error := syntax.next_sibling(tree, expression)
	expression_node, expression_node_error := syntax.node(tree, expression)
	if next_error != .None || expression_node_error != .None {return {}, "", false, .Invalid_Value}
	if next != 0 || expression_node.kind != .Literal_Expression ||
	   expression_node.tokens.end != expression_node.tokens.start + 1 {return {}, "", false, .None}
	token, token_error = syntax.token(tree, expression_node.tokens.start)
	if token_error != .None {return {}, "", false, .Invalid_Value}
	if token.kind != .String && token.kind != .Raw_String {return {}, "", false, .None}
	path := ""
	found := false
	for entry in paths {
		if entry.file != file || entry.declaration != declaration {continue}
		if found || entry.path == "" {return {}, "", false, .Invalid_Value}
		path, found = entry.path, true
	}
	if !found {return {}, "", false, .None}
	name, supported := retained_foreign_path_name(path)
	if !supported {return {}, "", false, .None}
	return operator_node.span, name, true, .None
}

@(private="package", require_results)
retained_foreign_import :: proc(tree: syntax.Tree, item: syntax.Node_ID, text: string, paths: []Retained_Foreign_Import_Path) -> (syntax.Node_ID, source.Span, string, bool, bool, Error) {
	node, error := syntax.node(tree, item)
	if error != .None {return 0, {}, "", false, false, .Invalid_Value}
	declaration := item
	list := syntax.Node_ID(0)
	if node.kind == .Attributed_Declaration {
		list, error = syntax.first_child(tree, item)
		if error != .None || list == 0 {return 0, {}, "", false, false, .Invalid_Value}
		declaration, error = syntax.next_sibling(tree, list)
		if error != .None || declaration == 0 {return 0, {}, "", false, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		if next_error != .None || next != 0 {return 0, {}, "", false, false, .Invalid_Value}
		node, error = syntax.node(tree, declaration)
		if error != .None {return 0, {}, "", false, false, .Invalid_Value}
	}
	if node.kind == .Region {
		declaration, error = syntax.first_child(tree, declaration)
		if error != .None || declaration == 0 {return 0, {}, "", false, false, .Invalid_Value}
		next, next_error := syntax.next_sibling(tree, declaration)
		if next_error != .None || next != 0 {return 0, {}, "", false, false, .Invalid_Value}
		node, error = syntax.node(tree, declaration)
		if error != .None {return 0, {}, "", false, false, .Invalid_Value}
	}
	if node.kind != .Foreign_Import_Declaration {return 0, {}, "", false, false, .None}
	child, child_error := syntax.first_child(tree, declaration)
	if child_error != .None {return 0, {}, "", false, false, .Invalid_Value}
	name := source.Span{}
	for child != 0 {
		part, part_error := syntax.node(tree, child)
		if part_error != .None {return 0, {}, "", false, false, .Invalid_Value}
		if part.kind == .Name {
			if name.file != 0 {return 0, {}, "", false, false, .Invalid_Value}
			name = part.span
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return 0, {}, "", false, false, .Invalid_Value}
	}
	spelling := ""
	if name.file == 0 {
		implicit_span, implicit_name, matched, implicit_error := retained_implicit_foreign_name(tree, declaration, node.span.file, paths)
		if implicit_error != .None {return 0, {}, "", false, false, implicit_error}
		if !matched {return 0, {}, "", false, false, .None}
		name, spelling = implicit_span, implicit_name
	} else {
		if name.end <= name.start || name.end > u64(len(text)) {return 0, {}, "", false, false, .Invalid_Value}
		spelling = text[int(name.start):int(name.end)]
	}
	exported := false
	if list != 0 {
		list_node, list_error := syntax.node(tree, list)
		if list_error != .None || list_node.kind != .Attribute_List {return 0, {}, "", false, false, .Invalid_Value}
		group, group_error := syntax.first_child(tree, list)
		if group_error != .None {return 0, {}, "", false, false, .Invalid_Value}
		for group != 0 {
			group_node, group_node_error := syntax.node(tree, group)
			operator, operator_error := syntax.first_child(tree, group)
			if group_node_error != .None || group_node.kind != .Attribute_Group ||
			   operator_error != .None || operator == 0 {return 0, {}, "", false, false, .Invalid_Value}
			contents, contents_error := syntax.next_sibling(tree, operator)
			if contents_error != .None || contents == 0 {return 0, {}, "", false, false, .Invalid_Value}
			contents_node, contents_node_error := syntax.node(tree, contents)
			if contents_node_error != .None {return 0, {}, "", false, false, .Invalid_Value}
			single := contents_node.kind == .Name
			entry := contents
			if !single {
				if contents_node.kind != .Attribute_Argument_List {return 0, {}, "", false, false, .Invalid_Value}
				entry, contents_error = syntax.first_child(tree, contents)
				if contents_error != .None {return 0, {}, "", false, false, .Invalid_Value}
			}
			for entry != 0 {
				attribute := entry
				if !single {
					entry_node, entry_error := syntax.node(tree, entry)
					if entry_error != .None || entry_node.kind != .Attribute_Entry {return 0, {}, "", false, false, .Invalid_Value}
					attribute, entry_error = syntax.first_child(tree, entry)
					if entry_error != .None || attribute == 0 {return 0, {}, "", false, false, .Invalid_Value}
				}
				attribute_node, attribute_error := syntax.node(tree, attribute)
				if attribute_error != .None || attribute_node.kind != .Name ||
				   attribute_node.span.end < attribute_node.span.start || attribute_node.span.end > u64(len(text)) {
					return 0, {}, "", false, false, .Invalid_Value
				}
				if text[int(attribute_node.span.start):int(attribute_node.span.end)] == "export" {exported = true}
				if single {break}
				entry, contents_error = syntax.next_sibling(tree, entry)
				if contents_error != .None {return 0, {}, "", false, false, .Invalid_Value}
			}
			group, group_error = syntax.next_sibling(tree, group)
			if group_error != .None {return 0, {}, "", false, false, .Invalid_Value}
		}
	}
	return declaration, name, spelling, exported, true, .None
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
retained_foreign_initializer_kind :: proc(tree: syntax.Tree, value: syntax.Node_ID) -> (Symbol_Kind, Error) {
	procedure, procedure_error := retained_expression_is_procedure(tree, value)
	if procedure_error != .None {return .Invalid, procedure_error}
	if procedure {return .Procedure, .None}
	_, node, unparen_error := retained_builtin_unparen(tree, value)
	if unparen_error != .None {return .Invalid, unparen_error}
	#partial switch node.kind {
	case .Procedure_Group, .Asm_Group, .Asm_Template:
		return .Invalid, .None
	case .Distinct_Type, .Helper_Type:
		return .Type_Name, .None
	case .Identifier_Expression:
		token, token_error := syntax.token(tree, node.tokens.start)
		if token_error != .None {return .Invalid, .Invalid_Value}
		if token.kind == .Kw_Typeid {return .Type_Name, .None}
	}
	if retained_type_constructor(node.kind) {return .Type_Name, .None}
	return .Constant, .None
}

@(private="package", require_results)
retained_foreign_value :: proc(tree: syntax.Tree, declaration: syntax.Node_ID) -> (syntax.Node_ID, syntax.Node_ID, Symbol_Kind, int, bool, Error) {
	node, error := syntax.node(tree, declaration)
	if error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	if node.kind != .Foreign_Value_Declaration {return 0, 0, .Invalid, 0, false, .None}
	names, names_error := syntax.first_child(tree, declaration)
	if names_error != .None || names == 0 {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	names_node, names_node_error := syntax.node(tree, names)
	if names_node_error != .None || names_node.kind != .Name_List {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	name, name_error := syntax.first_child(tree, names)
	if name_error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	count := 0
	for name != 0 {
		name_node, name_node_error := syntax.node(tree, name)
		if name_node_error != .None || name_node.kind != .Name {return 0, 0, .Invalid, 0, false, .Invalid_Value}
		count += 1
		name, name_error = syntax.next_sibling(tree, name)
		if name_error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	}
	if count == 0 {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	colon, colon_error := syntax.next_sibling(tree, names)
	if colon_error != .None || colon == 0 {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	colon_node, colon_node_error := syntax.node(tree, colon)
	if colon_node_error != .None || colon_node.kind != .Operator || colon_node.tokens.end != colon_node.tokens.start + 1 {
		return 0, 0, .Invalid, 0, false, .Invalid_Value
	}
	colon_token, colon_token_error := syntax.token(tree, colon_node.tokens.start)
	if colon_token_error != .None || colon_token.kind != .Colon {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	part, part_error := syntax.next_sibling(tree, colon)
	if part_error != .None || part == 0 {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	part_node, part_node_error := syntax.node(tree, part)
	if part_node_error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	if part_node.kind != .Operator {
		part, part_error = syntax.next_sibling(tree, part)
		if part_error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
		if part == 0 {return names, 0, .Variable, count, true, .None}
		part_node, part_node_error = syntax.node(tree, part)
		if part_node_error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	}
	if part_node.kind != .Operator || part_node.tokens.end != part_node.tokens.start + 1 {
		return 0, 0, .Invalid, 0, false, .None
	}
	token, token_error := syntax.token(tree, part_node.tokens.start)
	values, values_error := syntax.next_sibling(tree, part)
	if token_error != .None || values_error != .None || values == 0 {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	values_node, values_node_error := syntax.node(tree, values)
	next, next_error := syntax.next_sibling(tree, values)
	if values_node_error != .None || values_node.kind != .Expression_List || next_error != .None || next != 0 {
		return 0, 0, .Invalid, 0, false, .Invalid_Value
	}
	if token.kind == .Assign {return names, 0, .Variable, count, true, .None}
	if token.kind != .Colon {return 0, 0, .Invalid, 0, false, .None}
	value, value_error := syntax.first_child(tree, values)
	if value_error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	value_count := 0
	for value != 0 {
		member_kind, kind_error := retained_foreign_initializer_kind(tree, value)
		if kind_error != .None {return 0, 0, .Invalid, 0, false, kind_error}
		if member_kind == .Invalid {return 0, 0, .Invalid, 0, false, .None}
		value_count += 1
		value, value_error = syntax.next_sibling(tree, value)
		if value_error != .None {return 0, 0, .Invalid, 0, false, .Invalid_Value}
	}
	if value_count != count {return 0, 0, .Invalid, 0, false, .None}
	return names, values, .Constant, count, true, .None
}

@(private="package")
Retained_Foreign_When_Context :: struct {
	active, private, file_private, default_private, default_file_private: bool,
	block: syntax.Node_Ref,
}

@(private="package", require_results)
retained_foreign_when_context :: proc(input: Retained_Check_Input) -> (Retained_Foreign_When_Context, Error) {
	namespace, namespace_error := retained_when_namespace_item(input.tree, input.node)
	if namespace_error != .None {return {}, namespace_error}
	if !namespace {return {}, .Uncovered_Construct}
	current := input.node
	for current != 0 {
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		if node.kind == .Foreign_Declaration_Block {
			region, region_error := syntax.node(input.tree, node.parent)
			if region_error != .None || region.kind != .Foreign_Body_Region {return {}, .Invalid_Value}
			block, block_error := syntax.node(input.tree, region.parent)
			if block_error != .None || block.kind != .Foreign_Block_Declaration {return {}, .Invalid_Value}
			item := region.parent
			parent := block.parent
			if parent != 0 {
				parent_node, parent_error := syntax.node(input.tree, parent)
				if parent_error != .None {return {}, .Invalid_Value}
				if parent_node.kind == .Region {
					item, parent = parent, parent_node.parent
				}
			}
			if parent != 0 {
				parent_node, parent_error := syntax.node(input.tree, parent)
				if parent_error != .None {return {}, .Invalid_Value}
				if parent_node.kind == .Attributed_Declaration {item = parent}
			}
			view, view_error := source.view(input.snapshot)
			if view_error != .None {return {}, .Invalid_Value}
			result := Retained_Foreign_When_Context{active = true, block = {region.parent, block.span}}
			item_node, item_error := syntax.node(input.tree, item)
			if item_error != .None {return {}, .Invalid_Value}
			if item_node.kind == .Attributed_Declaration {
				list, list_error := syntax.first_child(input.tree, item)
				if list_error != .None || list == 0 {return {}, .Invalid_Value}
				supported: bool
				error: Error
				result.private, result.file_private, supported, error = retained_attributed_visibility(input.tree, list, view.text, input.text_reader)
				if error != .None {return {}, error}
				if !supported {return {}, .Uncovered_Construct}
			}
			supported: bool
			error: Error
			result.default_private, result.default_file_private, supported, error = retained_file_visibility(input.tree, view.text)
			if error != .None {return {}, error}
			if !supported {return {}, .Uncovered_Construct}
			return result, .None
		}
		current = node.parent
	}
	return {}, .None
}

@(private="package", require_results)
retained_collect_foreign_block :: proc(artifact: Artifact, package_scope, file_scope: Scope_ID, tree: syntax.Tree, text: string, reader: Text_Literal_Reader, file: source.File_ID, block: syntax.Node_ID, block_private, block_file_private, default_private, default_file_private: bool, output: []Collected_Declaration, report: ^Collection_Result, defer_when := false) -> (int, bool, Error) {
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
			if item_node.kind == .Empty_Statement {
				item, item_error = syntax.next_sibling(tree, item)
				if item_error != .None {return count, false, .Invalid_Value}
				continue
			}
			if item_node.kind == .When_Statement && defer_when {
				item, item_error = syntax.next_sibling(tree, item)
				if item_error != .None {return count, false, .Invalid_Value}
				continue
			}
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
			names, values, kind, name_count, supported, error := retained_foreign_value(tree, declaration)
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
			value := syntax.Node_ID(0)
			value_error: syntax.Error
			if values != 0 {
				value, value_error = syntax.first_child(tree, values)
				if value_error != .None || value == 0 {return count, false, .Invalid_Value}
			}
			for ordinal := 0; name != 0; ordinal += 1 {
				part, part_error := syntax.node(tree, name)
				if part_error != .None || part.span.file != file || part.span.end <= part.span.start ||
				   part.span.end > u64(len(text)) {return count, false, .Invalid_Value}
				member_kind := kind
				if values != 0 {
					kind_error: Error
					member_kind, kind_error = retained_foreign_initializer_kind(tree, value)
					if kind_error != .None {return count, false, kind_error}
					if member_kind == .Invalid {return count, false, .Invalid_Value}
				}
				if pass == 1 {
					spelling := text[int(part.span.start):int(part.span.end)]
					scope := file_scope if file_private else package_scope
					symbol, symbol_error := artifact_symbol(artifact, spelling, scope, member_kind, 0, private, part.span)
					if symbol_error != .None {return count, false, symbol_error}
					output[index] = {symbol, file, declaration, ordinal}
					count += 1
				}
				if index == max(int) {return count, false, .Too_Large}
				index += 1
				name, name_error = syntax.next_sibling(tree, name)
				if name_error != .None {return count, false, .Invalid_Value}
				if values != 0 {
					value, value_error = syntax.next_sibling(tree, value)
					if value_error != .None {return count, false, .Invalid_Value}
				}
			}
			if name_count == 0 {return count, false, .Invalid_Value}
			item, item_error = syntax.next_sibling(tree, item)
			if item_error != .None {return count, false, .Invalid_Value}
		}
		if pass == 0 && index > len(output) {return 0, false, .Exhausted}
	}
	return count, complete, .None
}
