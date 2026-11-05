package semantic

import "../diagnostic"
import "../source"
import "../syntax"

Retained_Foreign_Library_Result :: struct {
	library: Symbol_ID,
	valid: bool,
}

@(private="package")
Retained_Foreign_Member :: struct {
	declaration: Retained_Declaration,
	block, name, initializer: syntax.Node_ID,
	kind: Symbol_Kind,
}

@(private="package", require_results)
retained_foreign_registered_member :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (Retained_Foreign_Member, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	if node.kind != .Foreign_Value_Declaration {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	entry: Retained_Declaration
	found := false
	for candidate in data.declarations {
		if candidate.collected.symbol != symbol {continue}
		if found {return {}, .Invalid_Value}
		entry, found = candidate, true
	}
	if !found || entry.file_scope != input.scope || entry.declaring_scope != input.scope ||
	   entry.collected.file != node.span.file || entry.collected.declaration != input.node {
		return {}, retained_uncovered_node(input, report)
	}
	file_found := false
	for file in input.declaration_files {
		if file.file != node.span.file {continue}
		if file_found || file.scope != input.scope || file.tree != input.tree || file.snapshot != input.snapshot {
			return {}, .Invalid_Value
		}
		file_found = true
	}
	if !file_found {return {}, retained_uncovered_node(input, report)}
	names, values, member_kind, member_count, supported, member_error := retained_foreign_value(input.tree, input.node)
	if member_error != .None {return {}, member_error}
	if !supported {return {}, retained_uncovered_node(input, report)}
	initializer := syntax.Node_ID(0)
	if values != 0 {
		initializer_error: syntax.Error
		initializer, initializer_error = syntax.first_child(input.tree, values)
		if initializer_error != .None || initializer == 0 {return {}, .Invalid_Value}
		for ordinal := 0; ordinal < entry.collected.value_index; ordinal += 1 {
			initializer, initializer_error = syntax.next_sibling(input.tree, initializer)
			if initializer_error != .None || initializer == 0 {return {}, .Invalid_Value}
		}
		member_kind, member_error = retained_foreign_initializer_kind(input.tree, initializer)
		if member_error != .None {return {}, member_error}
	}
	if member_kind != artifact.symbols[int(symbol) - 1].kind || entry.collected.value_index >= member_count {
		return {}, .Invalid_Value
	}
	names_node, names_node_error := syntax.node(input.tree, names)
	if names_node_error != .None || names_node.kind != .Name_List {return {}, .Invalid_Value}
	name, name_error := syntax.first_child(input.tree, names)
	if name_error != .None {return {}, .Invalid_Value}
	ordinal := 0
	for name != 0 && ordinal < entry.collected.value_index {
		name, name_error = syntax.next_sibling(input.tree, name)
		if name_error != .None {return {}, .Invalid_Value}
		ordinal += 1
	}
	if name == 0 {return {}, .Invalid_Value}
	name_node, name_node_error := syntax.node(input.tree, name)
	view, view_error := source.view(input.snapshot)
	if name_node_error != .None || view_error != .None || name_node.kind != .Name ||
	   name_node.span != artifact.symbols[int(symbol) - 1].span ||
	   name_node.span.end <= name_node.span.start || name_node.span.end > u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	if member_name(artifact, artifact.symbols[int(symbol) - 1]) != view.text[int(name_node.span.start):int(name_node.span.end)] {
		return {}, .Invalid_Value
	}
	current := node.parent
	block := syntax.Node_ID(0)
	for current != 0 {
		parent, parent_error := syntax.node(input.tree, current)
		if parent_error != .None {return {}, .Invalid_Value}
		if parent.kind == .Foreign_Declaration_Block {
			region, region_error := syntax.node(input.tree, parent.parent)
			if region_error != .None || region.kind != .Foreign_Body_Region {return {}, .Invalid_Value}
			outer, outer_error := syntax.node(input.tree, region.parent)
			if outer_error != .None || outer.kind != .Foreign_Block_Declaration {return {}, .Invalid_Value}
			block = region.parent
			break
		}
		#partial switch parent.kind {
		case .Attributed_Declaration, .Block_Statement, .When_Statement, .Region:
			current = parent.parent
		case:
			return {}, retained_uncovered_node(input, report)
		}
	}
	if block == 0 {return {}, retained_uncovered_node(input, report)}
	namespace, namespace_error := retained_when_namespace_item(input.tree, block)
	if namespace_error != .None {return {}, namespace_error}
	if !namespace {return {}, retained_uncovered_node(input, report)}
	body, matched, block_error := retained_foreign_block(input.tree, block)
	if block_error != .None {return {}, block_error}
	if !matched || body != current {return {}, .Invalid_Value}
	return {declaration = entry, block = block, name = name, initializer = initializer, kind = member_kind}, .None
}

@(require_results)
retained_check_foreign_member_library :: proc(input: Retained_Check_Input, symbol: Symbol_ID, report: ^Uncovered_Report) -> (Retained_Foreign_Library_Result, Error) {
	member, member_error := retained_foreign_registered_member(input, symbol, report)
	if member_error != .None {return {}, member_error}
	if member.kind != .Procedure && member.kind != .Variable {
		return {}, retained_uncovered_node(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return {}, .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, member.block)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	header, header_error := syntax.next_sibling(input.tree, operator)
	if header_error != .None || header == 0 {return {}, .Invalid_Value}
	header_node, header_node_error := syntax.node(input.tree, header)
	if header_node_error != .None {return {}, .Invalid_Value}
	if header_node.kind == .Foreign_Body_Region {return {valid = true}, .None}
	if header_node.kind != .Name {return {}, .Invalid_Value}
	if header_node.span.end <= header_node.span.start ||
	   header_node.span.end > u64(len(view.text)) {return {}, .Invalid_Value}
	spelling := view.text[int(header_node.span.start):int(header_node.span.end)]
	if spelling == "_" {return {valid = true}, .None}
	blocked := input
	blocked.node = header
	library, lookup_error := retained_lookup_checked(input, spelling, report)
	if lookup_error != .None && lookup_error != .Unresolved {return {}, lookup_error}
	prefix, suffix := "Undeclared name: ", ""
	if lookup_error == .None {
		if library == 0 || u64(library) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
		kind := artifact.symbols[int(library) - 1].kind
		if kind == .Library_Name {return {library = library, valid = true}, .None}
		if kind == .Constant {return {}, retained_uncovered_node(blocked, report)}
		prefix, suffix = "'", "' cannot be used as a library name"
	}
	if input.diagnostics == nil {return {}, retained_uncovered_node(blocked, report)}
	if len(spelling) > max(int) - len(prefix) || len(suffix) > max(int) - len(prefix) - len(spelling) {
		return {}, .Too_Large
	}
	text := make([]u8, len(prefix) + len(spelling) + len(suffix), input.scratch)
	if text == nil {return {}, .Allocation_Failed}
	defer delete(text, input.scratch)
	at := copy(text, prefix)
	at += copy(text[at:], spelling)
	at += copy(text[at:], suffix)
	diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM070", severity = .Error, primary = header_node.span, message = string(text[:at]),
	})
	if diagnostic_error != .None {return {}, diagnostic_error}
	return {}, .None
}
