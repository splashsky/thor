package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package")
retained_generic_same_tokens :: proc(a, b: string) -> bool {
	i, j := 0, 0
	for {
		for i < len(a) && (a[i] == ' ' || a[i] == '\t' || a[i] == '\r' || a[i] == '\n') {i += 1}
		for j < len(b) && (b[j] == ' ' || b[j] == '\t' || b[j] == '\r' || b[j] == '\n') {j += 1}
		if i == len(a) || j == len(b) {return i == len(a) && j == len(b)}
		if a[i] != b[j] {return false}
		i += 1
		j += 1
	}
}

@(private="package", require_results)
retained_generic_candidate :: proc(input: Retained_Check_Input, member: Retained_Operand, scratch: mem.Allocator, report: ^Uncovered_Report) -> (Call_Group_Member, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data, data_error := artifact_data(checker.artifact)
	if data_error != .None {return {}, data_error}
	if member.symbol == 0 || u64(member.symbol) > u64(len(data.symbols)) {return {}, .Invalid_Symbol}
	symbol := data.symbols[int(member.symbol) - 1]
	entry: Retained_Declaration
	found := false
	for candidate in checker.declarations {
		if candidate.collected.symbol != member.symbol {continue}
		if found {return {}, .Invalid_Value}
		entry, found = candidate, true
	}
	if !found || entry.declaring_scope != entry.file_scope || entry.enclosing_procedure != 0 {
		return {}, .Uncovered_Construct
	}
	file: Retained_Declaration_File
	found = false
	for candidate in input.declaration_files {
		if candidate.file != entry.collected.file {continue}
		if found {return {}, .Invalid_Value}
		file, found = candidate, true
	}
	if !found {return {}, .Uncovered_Construct}
	declaration_input, input_error := retained_declaration_input(input, entry, file, report)
	if input_error != .None {return {}, input_error}
	view, view_error := source.view(file.snapshot)
	if view_error != .None || source.validate_span(file.snapshot, symbol.span) != .None {
		return {}, .Invalid_Value
	}
	name := member_name(data, symbol)
	if name == "" || view.text[int(symbol.span.start):int(symbol.span.end)] != name {return {}, .Uncovered_Construct}
	type_node := syntax.Node_ID(0)
	value, value_error := retained_declaration_value_node(declaration_input, entry.collected, &type_node, report)
	if value_error != .None {return {}, value_error}
	value_node: syntax.Node
	value, value_node, value_error = retained_builtin_unparen(file.tree, value)
	if value_error != .None {return {}, value_error}
	if value_node.kind != .Procedure_Expression || type_node != 0 {return {}, .Uncovered_Construct}
	signature, signature_error := syntax.first_child(file.tree, value)
	if signature_error != .None || signature == 0 {return {}, .Invalid_Value}
	signature_node, signature_node_error := syntax.node(file.tree, signature)
	if signature_node_error != .None || signature_node.kind != .Procedure_Type ||
	   source.validate_span(file.snapshot, signature_node.span) != .None {return {}, .Invalid_Value}
	printed, printed_ok := render_group_signature(checker.artifact, member.type, input.description, scratch)
	if !printed_ok || !retained_generic_same_tokens(view.text[int(signature_node.span.start):int(signature_node.span.end)], printed) {
		return {}, .Uncovered_Construct
	}
	package_name := ""
	child, child_error := syntax.first_child(file.tree, 1)
	if child_error != .None {return {}, .Invalid_Value}
	for child != 0 {
		node, node_error := syntax.node(file.tree, child)
		if node_error != .None {return {}, .Invalid_Value}
		if node.kind == .Package_Clause {
			package_id, package_error := syntax.first_child(file.tree, child)
			if package_error != .None || package_id == 0 || package_name != "" {return {}, .Invalid_Value}
			package_node, package_node_error := syntax.node(file.tree, package_id)
			if package_node_error != .None || package_node.kind != .Name ||
			   source.validate_span(file.snapshot, package_node.span) != .None {return {}, .Invalid_Value}
			package_name = view.text[int(package_node.span.start):int(package_node.span.end)]
		}
		child, child_error = syntax.next_sibling(file.tree, child)
		if child_error != .None {return {}, .Invalid_Value}
	}
	if package_name == "" {return {}, .Uncovered_Construct}
	path := ""
	for mapping in input.source_location_files {
		if mapping.file != file.file {continue}
		if path != "" || mapping.path == "" {return {}, .Invalid_Value}
		path = mapping.path
	}
	if path == "" {return {}, .Uncovered_Construct}
	position, position_error := source.locate(file.snapshot, symbol.span.start)
	if position_error != .None {return {}, .Invalid_Value}
	line_buf, column_buf: [32]u8
	line := render_u64(position.line, line_buf[:])
	column := render_u64(position.column, column_buf[:])
	if len(package_name) > max(int) - len(name) - 1 ||
	   len(path) > max(int) - len(line) - len(column) - 3 {return {}, .Too_Large}
	qualified := make([]u8, len(package_name) + 1 + len(name), scratch)
	location := make([]u8, len(path) + len(line) + len(column) + 3, scratch)
	if qualified == nil || location == nil {return {}, .Allocation_Failed}
	at := copy(qualified, package_name)
	at += copy(qualified[at:], ".")
	copy(qualified[at:], name)
	at = copy(location, path)
	at += copy(location[at:], "(")
	at += copy(location[at:], line)
	at += copy(location[at:], ":")
	at += copy(location[at:], column)
	copy(location[at:], ")")
	return {proc_type = member.type, name = name, qualified = string(qualified), signature = printed, location = string(location)}, .None
}

@(private="package", require_results)
retained_generic_group_no_arguments :: proc(input: Retained_Check_Input, callee: Retained_Operand, callee_id: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, .Uncovered_Construct}
	node, node_error := syntax.node(input.tree, callee_id)
	if node_error != .None || node.span.end < node.span.start ||
	   node.span.end - node.span.start > u64((max(int) - 64) / 3) {return {}, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	spelling := make([]u8, int(node.span.end - node.span.start) * 3 + 64, scratch)
	if spelling == nil {return {}, .Allocation_Failed}
	length, spelling_error := retained_generic_where_spelling(input, callee_id, spelling)
	if spelling_error != .None {return {}, .Uncovered_Construct}
	checker := (^Retained_Checker_Data)(input.checker)
	data, data_error := artifact_data(checker.artifact)
	if data_error != .None {return {}, data_error}
	members := make([dynamic]Call_Group_Member, 0, 0, scratch)
	max_name, max_signature, locations := 0, 0, 0
	for entry in data.group_members {
		if entry.group != callee.symbol {continue}
		member, member_error := retained_resolved_entity(input.checker, entry.member)
		if member_error != .None {return {}, member_error}
		candidate, candidate_error := retained_generic_candidate(input, member, scratch, report)
		if candidate_error != .None {return {}, candidate_error}
		if append(&members, candidate) != 1 {return {}, .Allocation_Failed}
		max_name = max(max_name, len(candidate.qualified))
		max_signature = max(max_signature, len(candidate.signature))
		if len(candidate.location) > max(int) - locations {return {}, .Too_Large}
		locations += len(candidate.location)
	}
	if len(members) < 2 {return {}, .Uncovered_Construct}
	if max_name > max(int) - max_signature - 16 {return {}, .Too_Large}
	each := max_name + max_signature + 16
	if locations > max(int) - length - 256 {return {}, .Too_Large}
	if each > 0 && len(members) > (max(int) - locations - length - 256) / each {return {}, .Too_Large}
	text := make([]u8, len(members) * each + locations + length + 256, scratch)
	if text == nil {return {}, .Allocation_Failed}
	messages: [1]diagnostic.Message
	state := name_check_state{messages = messages[:], text = text}
	emit_no_match_multi(&state, node.span, string(spelling[:length]), members[:], nil, input.description, scratch, checker.artifact)
	if state.exhausted || state.diagnostics != 1 {return {}, .Uncovered_Construct}
	if error := retained_record_diagnostic(input.diagnostics, messages[0]); error != .None {return {}, error}
	return {mode = .Invalid, provenance = {input.node, node.span}}, .None
}
