package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_where_invalid :: proc(input: Retained_Check_Input, condition: syntax.Node_ID, caller: source.Snapshot, caller_span: source.Span, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, condition)
	if node_error != .None || source.validate_span(caller, caller_span) != .None {return .Invalid_Value}
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM024", severity = .Error, primary = node.span,
		message = "'where' clauses expect a constant boolean evaluation",
	}); error != .None {return error}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM024", severity = .Error, primary = caller_span, message = "at caller location",
	})
}

@(private="package", require_results)
retained_generic_proc_where_false :: proc(input: Retained_Check_Input, condition: syntax.Node_ID, bindings: []Retained_Polymorphic_Syntax_Binding, caller: source.Snapshot, caller_span: source.Span, report: ^Uncovered_Report) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	node, node_error := syntax.node(input.tree, condition)
	view, view_error := source.view(caller)
	position, position_error := source.locate(caller, caller_span.start)
	if node_error != .None || view_error != .None || position_error != .None ||
	   source.validate_span(caller, caller_span) != .None ||
	   node.span.end < node.span.start || node.span.end - node.span.start > u64((max(int) - 64) / 3) {
		return .Invalid_Value
	}
	if error := retained_program_record_obligation(input.checker, "Generic_Where_False", node.span, node.kind); error != .None {
		return error
	}
	if input.diagnostics.message_count < 0 || input.diagnostics.message_count > len(input.diagnostics.messages) {
		return .Invalid_Value
	}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	spelling := make([]u8, int(node.span.end - node.span.start) * 3 + 64, scratch)
	if spelling == nil {return .Allocation_Failed}
	length, spelling_error := retained_generic_where_spelling(input, condition, spelling)
	if spelling_error == .Uncovered_Construct || spelling_error == .Too_Small {return retained_uncovered_node(input, report)}
	if spelling_error != .None {return spelling_error}
	prefix := "'where' clause evaluated to false:\n\t"
	message := make([]u8, len(prefix) + length, scratch)
	if message == nil {return .Allocation_Failed}
	at := copy(message, prefix)
	copy(message[at:], spelling[:length])

	hashes := make([]u32, len(bindings), scratch)
	slots := make([]int, 16, scratch)
	notes := make([]string, len(bindings) + 3, scratch)
	if len(bindings) > 0 && hashes == nil || slots == nil || notes == nil {return .Allocation_Failed}
	for binding, index in bindings {
		hashes[index] = retained_generic_name_hash(binding.name)
		if index >= len(slots) - len(slots) / 4 {
			if len(slots) > max(int) / 2 {return .Too_Large}
			grown := make([]int, len(slots) * 2, scratch)
			if grown == nil {return .Allocation_Failed}
			for previous in slots {
				if previous != 0 {retained_generic_order_insert(grown, hashes, previous - 1)}
			}
			slots = grown
		}
		retained_generic_order_insert(slots, hashes, index)
	}
	notes[0] = " "
	notes[1] = "\tWith the following definitions:"
	data := (^Retained_Checker_Data)(input.checker)
	count := 2
	for entry in slots {
		if entry == 0 {continue}
		binding := bindings[entry - 1]
		value := ""
		separator := " :: "
		extra := ""
		digits: [32]u8
		exact_buffer: [256]u8
		if binding.kind == .Count {
			value = render_u64(binding.count, digits[:])
		} else if binding.kind == .Value {
			rendered := false
			value, rendered = render_deref_type(data.artifact, binding.value.type, input.description, scratch)
			if !rendered {return retained_uncovered_node(input, report)}
			formatted, format_error := retained_exact_format(input.checker, binding.value.exact, 32, exact_buffer[:], scratch)
			if format_error == .Too_Small {return retained_uncovered_node(input, report)}
			if format_error != .None {return format_error}
			separator, extra = " : ", formatted
		} else {
			rendered := false
			value, rendered = render_deref_type(data.artifact, binding.type, input.description, scratch)
			if !rendered {return retained_uncovered_node(input, report)}
		}
		extra_separator := ""
		if binding.kind == .Value {extra_separator = " : "}
		line := make([]u8, 3 + len(binding.name) + len(separator) + len(value) + len(extra_separator) + len(extra), scratch)
		if line == nil {return .Allocation_Failed}
		n := copy(line, "\t\t")
		n += copy(line[n:], binding.name)
		n += copy(line[n:], separator)
		n += copy(line[n:], value)
		n += copy(line[n:], extra_separator)
		n += copy(line[n:], extra)
		n += copy(line[n:], ";")
		notes[count] = string(line[:n])
		count += 1
	}
	line_digits, column_digits: [32]u8
	line_number := render_u64(position.line, line_digits[:])
	column_number := render_u64(position.column, column_digits[:])
	suffix := " at caller location"
	location := make([]u8, len(view.name) + len(line_number) + len(column_number) + len(suffix) + 3, scratch)
	if location == nil {return .Allocation_Failed}
	n := copy(location, view.name)
	for i in 0..<n {if location[i] == '\\' {location[i] = '/'}}
	n += copy(location[n:], "(")
	n += copy(location[n:], line_number)
	n += copy(location[n:], ":")
	n += copy(location[n:], column_number)
	n += copy(location[n:], ")")
	n += copy(location[n:], suffix)
	notes[count] = string(location[:n])
	count += 1
	return retained_generic_where_publish(input, report, node.span, string(message), notes[:count])
}

@(private="package", require_results)
retained_generic_where_publish :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: source.Span, message: string, notes: []string) -> Error {
	sink := input.diagnostics
	if sink == nil || sink.message_count < 0 || sink.message_count > len(sink.messages) {return .Invalid_Value}
	previous_index := -1
	for previous, index in sink.messages[:sink.message_count] {
		if previous.code != "SEM060" || previous.primary != span {continue}
		if previous_index >= 0 {return retained_uncovered_node(input, report)}
		previous_index = index
	}
	if previous_index >= 0 {
		previous := &sink.messages[previous_index]
		if previous.message != message {return retained_uncovered_node(input, report)}
		if sink.note_count < 0 || sink.note_count > len(sink.notes) ||
		   sink.text_count < 0 || sink.text_count > len(sink.text) {return .Invalid_Value}
		severity, budget_error := retained_diagnostic_prepare(sink, .Error)
		if budget_error != .None {return budget_error}
		if len(previous.notes) > max(int) - len(notes) - 1 {return .Exhausted}
		prefix := "'where' clause evaluated to false:\n"
		if len(message) < len(prefix) || message[:len(prefix)] != prefix {return .Invalid_Value}
		condition_note := message[len(prefix):]
		text_size := len(condition_note)
		for note in notes {
			if len(note) > max(int) - text_size {return .Exhausted}
			text_size += len(note)
		}
		if reserve_error := retained_diagnostic_reserve(sink, 0, 0, len(previous.notes) + len(notes) + 1, text_size); reserve_error != .None {
			return reserve_error
		}
		previous = &sink.messages[previous_index]
		start := sink.note_count
		for note in previous.notes {
			sink.notes[sink.note_count] = note
			sink.note_count += 1
		}
		sink.notes[sink.note_count] = retained_diagnostic_copy(sink, condition_note)
		sink.note_count += 1
		for note in notes {
			sink.notes[sink.note_count] = retained_diagnostic_copy(sink, note)
			sink.note_count += 1
		}
		previous.notes = sink.notes[start:sink.note_count]
		retained_diagnostic_committed(sink, severity)
		return .None
	}
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM060", severity = .Error, primary = span,
		message = message, notes = notes,
	})
}

@(private="package", require_results)
retained_check_polymorphic_where :: proc(input: Retained_Check_Input, clause: syntax.Node_ID, bindings: []Retained_Polymorphic_Syntax_Binding, caller: source.Snapshot, caller_span: source.Span, report: ^Uncovered_Report) -> (bool, Error) {
	where_input := input
	where_input.node = clause
	node, input_error := retained_check_node(where_input, report)
	if input_error != .None {return false, input_error}
	if input.lexical_body != nil || input.enclosing_procedure != 0 || input.control_flow != nil {
		return false, retained_uncovered_node(where_input, report)
	}
	if node.kind != .Where_Clause || source.validate_span(caller, caller_span) != .None {return false, .Invalid_Value}
	operator, operator_error := syntax.first_child(input.tree, clause)
	if operator_error != .None || operator == 0 {return false, .Invalid_Value}
	operator_node, operator_node_error := syntax.node(input.tree, operator)
	list, list_error := syntax.next_sibling(input.tree, operator)
	if operator_node_error != .None || operator_node.kind != .Operator || list_error != .None || list == 0 ||
	   u64(operator_node.tokens.end) != u64(operator_node.tokens.start) + 1 {return false, .Invalid_Value}
	token, token_error := syntax.token(input.tree, operator_node.tokens.start)
	list_node, list_node_error := syntax.node(input.tree, list)
	after, after_error := syntax.next_sibling(input.tree, list)
	if token_error != .None || token.kind != .Kw_Where || token.span != operator_node.span ||
	   list_node_error != .None || list_node.kind != .Expression_List || after_error != .None || after != 0 {
		return false, .Invalid_Value
	}
	condition, condition_error := syntax.first_child(input.tree, list)
	if condition_error != .None {return false, .Invalid_Value}
	if condition == 0 {return false, retained_uncovered_node(where_input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return false, .Invalid_Value}
	for binding, index in bindings {
		if source.validate_span(input.snapshot, binding.span) != .None ||
		   binding.name == "" || view.text[int(binding.span.start):int(binding.span.end)] != binding.name {
			return false, .Invalid_Value
		}
		for earlier in bindings[:index] {
			if earlier.name == binding.name {return false, .Invalid_Value}
		}
		if binding.kind == .Count {
			if binding.type != 0 || !retained_array_count_proven(binding.count) {return false, .Invalid_Value}
		} else if binding.kind == .Type {
			path: [65]Type_ID
			if binding.count != 0 || !retained_type_proven(artifact, binding.type, &path, 0) {return false, .Invalid_Type}
		} else if binding.kind == .Value {
			if binding.type != 0 || binding.count != 0 || binding.value.mode != .Constant ||
			   binding.value.exact == 0 || u64(binding.value.exact) > u64(len(data.values)) {
				return false, .Invalid_Value
			}
			path: [65]Type_ID
			if !retained_type_proven(artifact, binding.value.type, &path, 0) {return false, .Invalid_Type}
			class, class_error := retained_value_class(data.artifact, binding.value.type)
			if class_error != .None || (class != .Integer && class != .Bool) {return false, .Invalid_Type}
		} else {
			return false, .Invalid_Value
		}
	}
	scope, scope_error := artifact_scope(data.artifact, input.scope, .Block)
	if scope_error != .None {return false, scope_error}
	for binding in bindings {
		value := Retained_Operand{mode = .Type, type = binding.type}
		if binding.kind == .Count {
			value, input_error = retained_builtin_integer(where_input, node, binding.count)
			if input_error != .None {return false, input_error}
		} else if binding.kind == .Value {
			value = binding.value
		}
		if bind_error := retained_generic_bind(input.checker, scope, binding.name, value, binding.span); bind_error != .None {
			return false, bind_error
		}
	}
	for condition != 0 {
		nested := where_input
		nested.node, nested.scope, nested.expected_type, nested.diagnostics = condition, scope, 0, nil
		operand, error := check_retained_expression(nested, report)
		if error != .None {return false, error}
		if operand.type == 0 {return false, retained_uncovered_node(nested, report)}
		class, class_error := retained_value_class(data.artifact, operand.type)
		if class_error == .Invalid_Kind {return false, retained_uncovered_node(nested, report)}
		if class_error != .None {return false, class_error}
		if operand.mode == .Value || operand.mode == .Variable {
			return false, retained_generic_where_invalid(where_input, condition, caller, caller_span, report)
		}
		if operand.mode != .Constant || operand.exact == 0 ||
		   u64(operand.exact) > u64(len(data.values)) {return false, retained_uncovered_node(nested, report)}
		value := data.values[int(operand.exact) - 1].value
		if class != .Bool {
			return false, retained_generic_where_invalid(where_input, condition, caller, caller_span, report)
		}
		if value.kind != .Bool {return false, retained_uncovered_node(nested, report)}
		if !value.boolean {
			return false, retained_generic_proc_where_false(where_input, condition, bindings, caller, caller_span, report)
		}
		condition, condition_error = syntax.next_sibling(input.tree, condition)
		if condition_error != .None {return false, .Invalid_Value}
	}
	return true, .None
}
