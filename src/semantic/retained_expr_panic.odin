package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_compile_time_procedure_note :: proc(input: Retained_Check_Input, node: syntax.Node, scratch: mem.Allocator) -> (string, bool, Error) {
	lexical := (^Retained_Lexical_Body_Data)(input.lexical_body)
	if lexical == nil || lexical.parent != nil || lexical.name_owner == 0 ||
	   lexical.tree != input.tree || lexical.snapshot != input.snapshot ||
	   lexical.signature != input.enclosing_procedure {return "", false, .None}
	data := (^Retained_Checker_Data)(input.checker)
	handle, handle_error := retained_procedure_for_owner(data.artifact, lexical.name_owner)
	if handle_error == .Unresolved {return "", false, .None}
	if handle_error != .None {return "", false, handle_error}
	info, info_error := retained_procedure_info(data.artifact, handle)
	if info_error != .None {return "", false, info_error}
	if info.parent != 0 || info.body != lexical.body || info.signature != lexical.signature ||
	   info.file != node.span.file {return "", false, .None}
	cursor := input.node
	for cursor != lexical.body {
		current, current_error := syntax.node(input.tree, cursor)
		if current_error != .None {return "", false, .Invalid_Value}
		if current.parent == 0 || current.kind == .Procedure_Expression {return "", false, .None}
		cursor = current.parent
	}
	name, name_error := symbol_name(data.artifact, lexical.name_owner)
	if name_error != .None {return "", false, name_error}
	if name == "" {return "", false, .None}
	type, type_error := type_info(data.artifact, info.signature)
	if type_error != .None {return "", false, type_error}
	if type.kind != .Proc {return "", false, .None}
	signature, rendered := render_proc_source(data.artifact, type, input.description, scratch, 0)
	if !rendered {return "", false, .None}
	prefix, separator := "\tCalled within '", "' :: "
	if len(name) > max(int) - len(prefix) - len(separator) ||
	   len(signature) > max(int) - len(prefix) - len(separator) - len(name) {return "", false, .Too_Large}
	note := make([]u8, len(prefix) + len(name) + len(separator) + len(signature), scratch)
	if note == nil {return "", false, .Allocation_Failed}
	at := copy(note, prefix)
	at += copy(note[at:], name)
	at += copy(note[at:], separator)
	at += copy(note[at:], signature)
	return string(note[:at]), true, .None
}

@(private="package")
retained_expr_panic :: proc(input: Retained_Check_Input, arguments: syntax.Node_ID, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	node, error := retained_check_node(input, report)
	if error != .None {return {}, error}
	argument, argument_error := syntax.first_child(input.tree, arguments)
	if argument_error != .None || argument == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = argument, 0
	operand, check_error := check_retained_expression(nested, report)
	if check_error != .None {return {}, check_error}
	if (operand.mode != .Constant && operand.mode != .Variable && operand.mode != .Value) || operand.type == 0 {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	class, class_error := retained_value_class(data.artifact, operand.type)
	if class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if class_error != .None {return {}, class_error}
	if operand.mode != .Constant || class != .String {
		return retained_assert_invalid_argument(input, report, node, argument, "string")
	}
	if input.panic_policy == .Ignore {
		return {mode = .No_Value, diverges = true, provenance = {input.node, node.span}}, .None
	}
	if input.panic_policy == .Report {
		outside, outside_error := retained_proven_outside_procedure(input, node)
		if outside_error != .None {return {}, outside_error}
		if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		notes: [1]string
		note_count := 0
		if !outside {
			note, known, note_error := retained_compile_time_procedure_note(input, node, mem.dynamic_arena_allocator(&arena))
			if note_error != .None {return {}, note_error}
			if !known {return retained_expr_uncovered(input, report)}
			notes[0], note_count = note, 1
		}
		if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
		value := data.values[int(operand.exact) - 1].value
		if value.kind != .String || len(value.string_value) > int(max(i32)) {
			return retained_expr_uncovered(input, report)
		}
		length := len(value.string_value)
		for byte, i in value.string_value {
			if byte == 0 {length = i; break}
			if byte == '\r' || byte == '\n' {return retained_expr_uncovered(input, report)}
		}
		prefix := "Compile time panic: "
		if length > max(int) - len(prefix) {return {}, .Too_Large}
		text := make([]u8, len(prefix) + length, input.scratch)
		if text == nil {return {}, .Allocation_Failed}
		defer delete(text, input.scratch)
		at := copy(text, prefix)
		at += copy(text[at:], value.string_value[:length])
		finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = node.span,
		                              message = string(text[:at]), notes = notes[:note_count]}
		if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
		return {mode = .No_Value, diverges = true, provenance = {input.node, node.span}}, .None
	}
	return retained_expr_uncovered(input, report)
}
