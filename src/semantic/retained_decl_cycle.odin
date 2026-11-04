package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package")
Retained_Cycle_Entry :: struct {
	declaration: int,
	node: syntax.Node_ID,
	span: source.Span,
	spelling: string,
}

@(private="package", require_results)
retained_cycle_message :: proc(sink: ^Retained_Diagnostic_Sink, scratch: mem.Allocator, span: source.Span, prefix, name, suffix: string) -> Error {
	if len(name) > max(int) - len(prefix) || len(suffix) > max(int) - len(prefix) - len(name) {
		return .Too_Large
	}
	buffer := make([]u8, len(prefix) + len(name) + len(suffix), scratch)
	if buffer == nil {return .Allocation_Failed}
	defer delete(buffer, scratch)
	at := copy(buffer, prefix)
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], suffix)
	return retained_record_diagnostic(sink, diagnostic.Message{
		code = "SEM016", severity = .Error, primary = span, message = string(buffer[:at]),
	})
}

@(private="package", require_results)
retained_struct_self_cycle :: proc(input: Retained_Check_Input, nodes: []syntax.Node_ID, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil || len(nodes) == 0 {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	index := -1
	for entry, i in data.declarations {
		if entry.collected.symbol == input.retention_owner {index = i; break}
	}
	if index < 0 || data.declarations[index].state != .Resolving ||
	   data.declarations[index].named_struct_owner == 0 {return .Invalid_Value}
	name, name_error := symbol_name(data.artifact, input.retention_owner)
	span, span_error := symbol_span(data.artifact, input.retention_owner)
	if name_error != .None {return name_error}
	if span_error != .None {return span_error}
	span.end = span.start
	sink := input.diagnostics
	message_count, label_count, note_count, text_count := sink.message_count, sink.label_count, sink.note_count, sink.text_count
	error_count, budget_stopped := sink.error_count, sink.budget_stopped
	complete := false
	defer if !complete {
		sink.message_count, sink.label_count, sink.note_count, sink.text_count = message_count, label_count, note_count, text_count
		sink.error_count, sink.budget_stopped = error_count, budget_stopped
	}
	prefix, suffix := "Illegal declaration cycle of `", "`"
	if len(nodes) > 1 {prefix, suffix = "\t", " refers to"}
	error := retained_cycle_message(sink, input.scratch, span, prefix, name, suffix)
	if error == .Diagnostic_Limit {complete = true}
	if error != .None {return error}
	first := syntax.Node{}
	for id, i in nodes {
		node, node_error := syntax.node(input.tree, id)
		if node_error != .None {return .Invalid_Value}
		if i == 0 {first = node}
		error = retained_cycle_message(sink, input.scratch, node.span, "'", name, "' is not a type")
		if error == .Diagnostic_Limit {complete = true}
		if error != .None {return error}
	}
	data.declarations[index].operand = {mode = .Invalid, provenance = {nodes[0], first.span}}
	data.declarations[index].state = .Failed
	complete = true
	return .None
}

@(private="package", require_results)
retained_declaration_cycle :: proc(input: Retained_Check_Input, repeated: int, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	count := 0
	for cursor := data.active_declaration; cursor != 0; cursor = data.declarations[cursor - 1].parent {
		if cursor < 0 || cursor > len(data.declarations) || count >= len(data.declarations) {
			return {}, .Invalid_Value
		}
		count += 1
	}
	if count == 0 {return {}, .Invalid_Value}
	path := make([]Retained_Cycle_Entry, count, input.scratch)
	if path == nil {return {}, .Allocation_Failed}
	defer delete(path, input.scratch)
	cursor := data.active_declaration
	for i := count - 1; i >= 0; i -= 1 {
		path[i].declaration = cursor - 1
		cursor = data.declarations[cursor - 1].parent
	}
	head := -1
	for entry, i in path {
		if entry.declaration == repeated {head = i; break}
	}
	if head < 0 {return {}, .Invalid_Value}
	for &entry, i in path {
		declaration := data.declarations[entry.declaration]
		if declaration.state != .Resolving {return {}, .Invalid_Value}
		if declaration.declaring_scope != declaration.file_scope {
			return {}, retained_uncovered_node(input, report)
		}
		if declaration.typed && (i < head || count - head != 1) {
			return {}, retained_uncovered_node(input, report)
		}
		file_index := -1
		for file, index in input.declaration_files {
			if file.file != declaration.collected.file {continue}
			if file_index >= 0 {return {}, .Invalid_Value}
			file_index = index
		}
		if file_index < 0 {return {}, retained_uncovered_node(input, report)}
		file := input.declaration_files[file_index]
		if file.scope != declaration.file_scope {return {}, .Invalid_Scope}
		decl_node, decl_error := syntax.node(file.tree, declaration.collected.declaration)
		if decl_error != .None {return {}, .Invalid_Value}
		if decl_node.parent != 0 {
			parent_node, parent_error := syntax.node(file.tree, decl_node.parent)
			if parent_error != .None {return {}, .Invalid_Value}
			if parent_node.kind == .Attributed_Declaration {
				return {}, retained_uncovered_node(input, report)
			}
		}
		view, view_error := source.view(file.snapshot)
		if view_error != .None {return {}, .Invalid_Value}
		current := declaration.value_node
		node, node_error := syntax.node(file.tree, current)
		if node_error != .None {return {}, .Invalid_Value}
		for node.kind == .Parenthesized_Expression {
			child, child_error := syntax.first_child(file.tree, current)
			if child_error != .None || child == 0 {return {}, .Invalid_Value}
			next, next_error := syntax.next_sibling(file.tree, child)
			if next_error != .None || next != 0 {return {}, .Invalid_Value}
			current = child
			node, node_error = syntax.node(file.tree, current)
			if node_error != .None {return {}, .Invalid_Value}
		}
		if node.kind != .Identifier_Expression {return {}, retained_uncovered_node(input, report)}
		if node.span.file != view.file || node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
			return {}, .Invalid_Value
		}
		spelling := view.text[int(node.span.start):int(node.span.end)]
		if spelling == "_" {return {}, retained_uncovered_node(input, report)}
		lookup_input := input
		lookup_input.scope, lookup_input.tree, lookup_input.snapshot, lookup_input.node =
			file.scope, file.tree, file.snapshot, current
		target, lookup_error := retained_lookup_checked(lookup_input, spelling, report)
		if lookup_error != .None {return {}, lookup_error}
		next := repeated if i == count - 1 else path[i + 1].declaration
		if target != data.declarations[next].collected.symbol {return {}, retained_uncovered_node(input, report)}
		entry.node, entry.span, entry.spelling = current, node.span, spelling
	}
	sink := input.diagnostics
	message_count, label_count, note_count, text_count := sink.message_count, sink.label_count, sink.note_count, sink.text_count
	complete := false
	defer if !complete {
		sink.message_count, sink.label_count, sink.note_count, sink.text_count = message_count, label_count, note_count, text_count
	}
	for i := head; i < count; i += 1 {
		symbol := data.declarations[path[i].declaration].collected.symbol
		name, name_error := symbol_name(data.artifact, symbol)
		span, span_error := symbol_span(data.artifact, symbol)
		if name_error != .None {return {}, name_error}
		if span_error != .None {return {}, span_error}
		span.end = span.start
		prefix, suffix := "\t", " refers to"
		if i == head {prefix, suffix = "Illegal declaration cycle of `", "`"}
		if error := retained_cycle_message(sink, input.scratch, span, prefix, name, suffix); error != .None {
			return {}, error
		}
	}
	for entry in path {
		symbol := data.declarations[entry.declaration].collected.symbol
		kind, kind_error := symbol_kind(data.artifact, symbol)
		if kind_error != .None {return {}, kind_error}
		if kind == .Variable {continue}
		if error := retained_cycle_message(sink, input.scratch, entry.span, "Invalid declaration value '", entry.spelling, "'"); error != .None {
			return {}, error
		}
	}
	for entry in path {
		invalid := Retained_Operand{mode = .Invalid, provenance = {entry.node, entry.span}}
		data.declarations[entry.declaration].operand = invalid
		data.declarations[entry.declaration].state = .Failed
	}
	complete = true
	return data.declarations[repeated].operand, .None
}
