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

@(private="package")
Retained_Type_Cycle :: struct {
	path: []int,
	node: syntax.Node_ID,
	span: source.Span,
	emitted: bool,
}

@(private="package", require_results)
retained_self_cycle_variant :: proc(tree: syntax.Tree, variant: syntax.Node_ID, cycles: []syntax.Node_ID) -> (bool, Error) {
	inner, _, error := retained_builtin_unparen(tree, variant)
	if error != .None {return false, error}
	for cycle in cycles {
		if cycle == inner {return true, .None}
	}
	return false, .None
}

@(private="package")
retained_type_cycle_starts :: proc "contextless" (data: ^Retained_Checker_Data, index: int) -> bool {
	for cycle in data.type_cycles {
		if len(cycle.path) != 0 && cycle.path[0] == index {return true}
	}
	return false
}

@(private="package")
retained_type_cycle_includes :: proc "contextless" (data: ^Retained_Checker_Data, index: int) -> bool {
	for cycle in data.type_cycles {
		for member in cycle.path {if member == index {return true}}
	}
	return false
}

@(private="package", require_results)
retained_type_cycle_record :: proc(data: ^Retained_Checker_Data, head: int, node: syntax.Node_ID, span: source.Span) -> (int, Error) {
	count := 0
	for cursor := data.active_declaration; ; cursor = data.declarations[cursor - 1].parent {
		if cursor <= 0 || cursor > len(data.declarations) || count >= len(data.declarations) {return 0, .Invalid_Value}
		count += 1
		if cursor == head + 1 {break}
	}
	path := make([]int, count, data.allocator)
	if path == nil {return 0, .Allocation_Failed}
	cursor := data.active_declaration
	for i := count - 1; i >= 0; i -= 1 {
		path[i] = cursor - 1
		cursor = data.declarations[cursor - 1].parent
	}
	for cycle, i in data.type_cycles {
		if cycle.node != node || cycle.span != span || len(cycle.path) != len(path) {continue}
		same := true
		for index, path_index in cycle.path {
			if index != path[path_index] {same = false; break}
		}
		if same {delete(path, data.allocator); return i, .None}
	}
	if data.type_cycles == nil {
		cycles, allocation_error := make([dynamic]Retained_Type_Cycle, 0, 0, data.allocator)
		if allocation_error != nil {delete(path, data.allocator); return 0, .Allocation_Failed}
		data.type_cycles = cycles
	}
	if len(data.type_cycles) == max(int) {delete(path, data.allocator); return 0, .Too_Large}
	if reserve(&data.type_cycles, len(data.type_cycles) + 1) != nil {
		delete(path, data.allocator)
		return 0, .Allocation_Failed
	}
	append(&data.type_cycles, Retained_Type_Cycle{path, node, span, false})
	return len(data.type_cycles) - 1, .None
}

@(private="package", require_results)
retained_type_cycle_found :: proc(input: Retained_Check_Input, head: int, node: syntax.Node_ID, span: source.Span, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	index, record_error := retained_type_cycle_record(data, head, node, span)
	if record_error != .None {return record_error}
	return retained_type_cycle_replay_one(input, index)
}

@(private="package", require_results)
retained_type_cycle_replay_one :: proc(input: Retained_Check_Input, index: int) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	if index < 0 || index >= len(data.type_cycles) || input.diagnostics == nil {return .Invalid_Value}
	if data.type_cycles[index].emitted {return .None}
	sink := input.diagnostics
	snapshot := sink^
	error := retained_type_cycle_lines(input, data.type_cycles[index].path, data.type_cycles[index].span)
	if error != .None && error != .Diagnostic_Limit {
		sink.message_count, sink.label_count, sink.note_count, sink.text_count =
			snapshot.message_count, snapshot.label_count, snapshot.note_count, snapshot.text_count
		sink.error_count, sink.budget_stopped = snapshot.error_count, snapshot.budget_stopped
	}
	if error != .None {return error}
	data.type_cycles[index].emitted = true
	return .None
}

@(private="package", require_results)
retained_type_cycle_replay :: proc(input: Retained_Check_Input, declaration: int, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	for cycle, i in data.type_cycles {
		if cycle.emitted {continue}
		member := false
		for index in cycle.path {
			if index == declaration {member = true; break}
		}
		if !member {continue}
		if input.diagnostics == nil {return retained_uncovered_node(input, report)}
		if error := retained_type_cycle_replay_one(input, i); error != .None {return error}
	}
	return .None
}

@(private="package", require_results)
retained_type_cycle_emit :: proc(input: Retained_Check_Input, head: int, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	if input.diagnostics == nil {return {}, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	first := -1
	for cycle, i in data.type_cycles {
		if len(cycle.path) != 0 && cycle.path[0] == head {first = i; break}
	}
	if first < 0 {return {}, .Invalid_Value}
	connected := make([]bool, len(data.type_cycles), input.scratch)
	if connected == nil {return {}, .Allocation_Failed}
	defer delete(connected, input.scratch)
	connected[first] = true
	for changed := true; changed; {
		changed = false
		for cycle, i in data.type_cycles {
			if connected[i] {continue}
			for previous, j in data.type_cycles {
				if !connected[j] {continue}
				for member in cycle.path {
					for old in previous.path {
						if member == old {connected[i], changed = true, true; break}
					}
					if connected[i] {break}
				}
				if connected[i] {break}
			}
		}
	}
	for cycle, cycle_index in data.type_cycles {
		if !connected[cycle_index] {continue}
		for index in cycle.path {
			if index < 0 || index >= len(data.declarations) {return {}, .Invalid_Value}
			entry := data.declarations[index]
			if entry.state != .Resolving && entry.state != .Constructed && entry.state != .Failed {
				return {}, retained_uncovered_node(input, report)
			}
			found := false
			for file in input.declaration_files {
				if file.file != entry.collected.file {continue}
				if found {return {}, .Invalid_Value}
				found = true
				if _, node_error := syntax.node(file.tree, entry.value_node); node_error != .None {return {}, .Invalid_Value}
			}
			if !found {return {}, retained_uncovered_node(input, report)}
		}
	}
	sink := input.diagnostics
	message_count, label_count, note_count, text_count := sink.message_count, sink.label_count, sink.note_count, sink.text_count
	error_count, budget_stopped := sink.error_count, sink.budget_stopped
	complete := false
	defer if !complete {
		sink.message_count, sink.label_count, sink.note_count, sink.text_count = message_count, label_count, note_count, text_count
		sink.error_count, sink.budget_stopped = error_count, budget_stopped
	}
	for occurrence, i in data.type_cycles {
		if !connected[i] || occurrence.emitted {continue}
		error := retained_type_cycle_lines(input, occurrence.path, occurrence.span)
		if error == .Diagnostic_Limit {complete = true}
		if error != .None {return {}, error}
	}
	for &occurrence, i in data.type_cycles {
		if connected[i] {occurrence.emitted = true}
	}
	for occurrence in data.type_cycles {
		if len(occurrence.path) == 0 || occurrence.path[0] != head {continue}
		for index in occurrence.path {
			entry := data.declarations[index]
			for file in input.declaration_files {
				if file.file != entry.collected.file {continue}
				node, _ := syntax.node(file.tree, entry.value_node)
				data.declarations[index].operand = {mode = .Invalid, provenance = {entry.value_node, node.span}}
				data.declarations[index].state = .Failed
				break
			}
		}
	}
	complete = true
	return data.declarations[head].operand, .None
}

@(private="package", require_results)
retained_type_cycle_lines :: proc(input: Retained_Check_Input, path: []int, occurrence: source.Span) -> Error {
	if len(path) == 0 {return .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	head := data.declarations[path[0]].collected.symbol
	name, name_error := symbol_name(data.artifact, head)
	span, span_error := symbol_span(data.artifact, head)
	if name_error != .None {return name_error}
	if span_error != .None {return span_error}
	span.end = span.start
	if error := retained_cycle_message(input.diagnostics, input.scratch, span, "Illegal declaration cycle of `", name, "`"); error != .None {
		return error
	}
	for index in path {
		symbol := data.declarations[index].collected.symbol
		member, member_error := symbol_name(data.artifact, symbol)
		member_span, member_span_error := symbol_span(data.artifact, symbol)
		if member_error != .None {return member_error}
		if member_span_error != .None {return member_span_error}
		member_span.end = member_span.start
		for _ in 0..<2 {
			if error := retained_cycle_message(input.diagnostics, input.scratch, member_span, "\t", member, " refers to"); error != .None {
				return error
			}
		}
	}
	if error := retained_cycle_message(input.diagnostics, input.scratch, span, "\t", name, ""); error != .None {return error}
	return retained_cycle_message(input.diagnostics, input.scratch, occurrence, "'", name, "' is not a type")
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
		if current == 0 {return {}, retained_uncovered_node(input, report)}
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
