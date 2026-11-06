package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_value_conversion_error :: proc(input: Retained_Check_Input, argument: syntax.Node_ID, value: Retained_Operand, destination: Type_ID, owner: Symbol_ID, callee_span: source.Span, report: ^Uncovered_Report) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	if input.diagnostics == nil {return false, .Uncovered_Construct}
	if value.mode != .Constant || value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {return false, .Invalid_Value}
	basic, basic_error := retained_basic_info(checker.artifact, value.type)
	if basic_error != .None {return false, basic_error}
	source_name := "untyped integer"
	if basic.untyped == .Float {source_name = "untyped float"}
	if basic.untyped == .String {source_name = "untyped string"}
	if basic.untyped == .Bool {source_name = "untyped bool"}
	node, node_error := syntax.node(input.tree, argument)
	if node_error != .None || source.validate_span(input.snapshot, node.span) != .None ||
	   node.span.end - node.span.start > u64((max(int) - 64) / 3) {return false, .Invalid_Value}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	spelling := make([]u8, int(node.span.end - node.span.start) * 3 + 64, scratch)
	if spelling == nil {return false, .Allocation_Failed}
	length, spelling_error := retained_generic_where_spelling(input, argument, spelling)
	if spelling_error == .Uncovered_Construct || spelling_error == .Too_Small {return false, .None}
	if spelling_error != .None {return false, spelling_error}
	type_name, type_ok := render_deref_type(checker.artifact, destination, input.description, scratch)
	if !type_ok {return false, .None}
	formatted_buffer: [256]u8
	formatted, format_error := retained_exact_format(input.checker, value.exact, 32, formatted_buffer[:], scratch)
	if format_error == .Too_Small {return false, .None}
	if format_error != .None {return false, format_error}
	suggestion := ""
	if basic.untyped == .Integer || basic.untyped == .Float {
		zero := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = "0"}, {}, {}, {}}}
		is_zero, zero_error := exact_compare(.Equal, checker.values[int(value.exact) - 1].value, zero, scratch)
		if zero_error != .None {return false, zero_error}
		if is_zero {
			class, class_error := retained_value_class(checker.artifact, destination)
			if class_error != .None {return false, class_error}
			if class == .Bool {suggestion = " - Did you want 'false'?"}
			if class == .String {suggestion = " - Did you want '\"\"'?"}
		}
	}
	parts := [?]string{"Cannot convert '", string(spelling[:length]), "' to '", type_name, "' from '", source_name, "', got ", formatted, suggestion}
	size := 0
	for part in parts {
		if len(part) > max(int) - size {return false, .Too_Large}
		size += len(part)
	}
	message := make([]u8, size, scratch)
	if message == nil {return false, .Allocation_Failed}
	at := 0
	for part in parts {at += copy(message[at:], part)}
	if owner != 0 {
		recheck := input
		recheck.node, recheck.expected_type, recheck.diagnostics = argument, 0, nil
		if _, recheck_error := check_retained_expression(recheck, report); recheck_error != .None {return false, recheck_error}
		if dependency_error := retained_reference_dependency(input, owner, callee_span); dependency_error != .None {return false, dependency_error}
	}
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = node.span, message = string(message),
	})
	return error == .None, error
}

@(private="package", require_results)
retained_generic_bool_conversion :: proc(input: Retained_Check_Input, argument: syntax.Node_ID, value: Retained_Operand, destination: Type_ID) -> (bool, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	basic, basic_error := retained_basic_info(checker.artifact, value.type)
	if basic_error != .None {return false, basic_error}
	if basic.untyped != .Bool || value.mode != .Constant {return false, .None}
	class, class_error := retained_value_class(checker.artifact, destination)
	if class_error != .None {return false, class_error}
	if class != .Integer {return false, .None}
	if value.exact == 0 || u64(value.exact) > u64(len(checker.values)) {return false, .Invalid_Value}
	exact := checker.values[int(value.exact) - 1].value
	if exact.kind != .Bool {return false, .Invalid_Value}
	if input.diagnostics == nil {return false, .Uncovered_Construct}
	node, node_error := syntax.node(input.tree, argument)
	if node_error != .None || source.validate_span(input.snapshot, node.span) != .None {
		return false, .Invalid_Value
	}
	if node.span.end - node.span.start > u64(max(int) - 1) {return false, .Too_Large}
	spelling := make([]u8, int(node.span.end - node.span.start) + 1, input.scratch)
	if spelling == nil {return false, .Allocation_Failed}
	defer delete(spelling, input.scratch)
	length, spelling_error := retained_generic_where_spelling(input, argument, spelling)
	if spelling_error != .None {return false, spelling_error}
	type_name, type_ok := render_deref_type(checker.artifact, destination, input.description, input.scratch)
	if !type_ok {return false, .Uncovered_Construct}
	prefix := "Cannot convert untyped value '"
	middle := "' to '"
	suffix := "' from 'untyped bool'"
	if !exact.boolean {suffix = "' from 'untyped bool' - Did you want '{}'?"}
	if length > max(int) - len(prefix) - len(middle) - len(suffix) ||
	   len(type_name) > max(int) - len(prefix) - length - len(middle) - len(suffix) {
		return false, .Too_Large
	}
	total := len(prefix) + length + len(middle) + len(type_name) + len(suffix)
	message := make([]u8, total, input.scratch)
	if message == nil {return false, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling[:length])
	at += copy(message[at:], middle)
	at += copy(message[at:], type_name)
	copy(message[at:], suffix)
	error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM015", severity = .Error, primary = node.span, message = string(message),
	})
	return error == .None, error
}
